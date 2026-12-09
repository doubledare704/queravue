package tasks

import (
	"context"
	"errors"
	"fmt"
	"math"
	"sort"
	"strings"

	"google.golang.org/protobuf/proto"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/schemadiff"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

const maxCompareDataPairs = 200

type compareRunner struct {
	connections *connections.Service
	stateDir    string
}

// NewCompareRunner returns the COMPARE runner.
func NewCompareRunner(d RunnerDeps) Runner {
	return &compareRunner{connections: d.Connections, stateDir: d.StateDir}
}

func (r *compareRunner) Kind() Kind { return KindCompare }

func (r *compareRunner) Validate(ctx context.Context, job Job) error {
	spec, ok := job.Spec.(*queravuev1.CompareSpec)
	if !ok || spec == nil {
		return &RunError{Kind: ErrorInternal, Message: "the job has no compare settings"}
	}
	if spec.GetSourceConnectionId() == "" || spec.GetTargetConnectionId() == "" {
		return &RunError{Kind: ErrorMapping, Message: "source and target connections are required"}
	}
	if !spec.GetSchema() && !spec.GetData() {
		return &RunError{Kind: ErrorMapping, Message: "enable schema compare, data compare, or both"}
	}
	if spec.GetSchema() && spec.GetSourceConnectionId() == spec.GetTargetConnectionId() &&
		strings.EqualFold(strings.TrimSpace(spec.GetSourceDatabase()), strings.TrimSpace(spec.GetTargetDatabase())) {
		return &RunError{Kind: ErrorMapping, Message: "source and target cannot be the same connection and database"}
	}
	if spec.GetData() {
		if r.stateDir == "" {
			return &RunError{Kind: ErrorUnsupported, Message: "data compare has no state directory for its spill file"}
		}
		if n := len(spec.GetPairs()); n == 0 || n > maxCompareDataPairs {
			return &RunError{Kind: ErrorMapping, Message: "data compare takes 1 to 200 table pairs"}
		}
		sameConn := spec.GetSourceConnectionId() == spec.GetTargetConnectionId()
		for _, p := range spec.GetPairs() {
			if p.GetSource().GetTable() == "" || p.GetTarget().GetTable() == "" {
				return &RunError{Kind: ErrorMapping, Message: "every table pair needs a source and a target table"}
			}
			if sameConn && sameTableTarget(p, spec.GetSourceDatabase(), spec.GetTargetDatabase()) {
				return &RunError{Kind: ErrorMapping, Message: "a data compare pair cannot compare a table with itself"}
			}
		}
	}
	_, srcDesc, srcFound, err := r.lookupSide(ctx, spec.GetSourceConnectionId(), "source")
	if err != nil {
		return err
	}
	_, tgtDesc, tgtFound, err := r.lookupSide(ctx, spec.GetTargetConnectionId(), "target")
	if err != nil {
		return err
	}
	if spec.GetSchema() && srcFound && tgtFound {
		srcFam, srcOK := schemadiff.FamilyOf(srcDesc.Family)
		tgtFam, tgtOK := schemadiff.FamilyOf(tgtDesc.Family)
		if !srcOK || !tgtOK {
			return &RunError{Kind: ErrorUnsupported, Message: "schema compare does not support this engine"}
		}
		if srcFam != tgtFam {
			return &RunError{Kind: ErrorUnsupported, Message: "schema compare requires the same engine family on both sides"}
		}
	}
	if spec.GetData() && srcFound && tgtFound {
		srcDoc := srcDesc.HasCapability(engine.CapDocumentStore)
		tgtDoc := tgtDesc.HasCapability(engine.CapDocumentStore)
		if srcDoc != tgtDoc || (!srcDoc && (!srcDesc.HasCapability(engine.CapExecute) || !tgtDesc.HasCapability(engine.CapExecute))) {
			return &RunError{Kind: ErrorUnsupported, Message: "data compare requires two SQL connections or two document stores"}
		}
	}
	return nil
}

func (r *compareRunner) Run(ctx context.Context, job Job, env *RunEnv) (RunResult, error) {
	if err := r.Validate(ctx, job); err != nil {
		return RunResult{}, err
	}
	spec := job.Spec.(*queravuev1.CompareSpec)
	srcCfg, srcDesc, _, err := r.lookupSide(ctx, spec.GetSourceConnectionId(), "source")
	if err != nil {
		return RunResult{}, err
	}
	tgtCfg, _, _, err := r.lookupSide(ctx, spec.GetTargetConnectionId(), "target")
	if err != nil {
		return RunResult{}, err
	}
	srcConn, _, srcCleanup, err := openJobConnection(ctx, r.connections, spec.GetSourceConnectionId())
	if err != nil {
		return RunResult{}, classifyRunError(ctx, err, "source connection")
	}
	defer srcCleanup()
	tgtConn, _, tgtCleanup, err := openJobConnection(ctx, r.connections, spec.GetTargetConnectionId())
	if err != nil {
		return RunResult{}, classifyRunError(ctx, err, "target connection")
	}
	defer tgtCleanup()
	env.Log.Log(LevelInfo, "connected to source and target")

	var schemaDiffs uint64
	if spec.GetSchema() {
		family, ok := schemadiff.FamilyOf(srcDesc.Family)
		if !ok {
			return RunResult{}, &RunError{Kind: ErrorUnsupported, Message: "schema compare does not support this engine"}
		}
		schemaDiffs, err = runSchemaCompare(ctx, family, srcConn, spec.GetSourceDatabase(), tgtConn, spec.GetTargetDatabase(), env)
		if err != nil {
			return RunResult{}, classifyCompareError(ctx, err)
		}
	}

	var dataDiffs, onlySource, onlyTarget, changed uint64
	if spec.GetData() {
		if r.stateDir == "" {
			return RunResult{}, &RunError{Kind: ErrorUnsupported, Message: "data compare has no state directory for its spill file"}
		}
		dataDiffs, onlySource, onlyTarget, changed, err = r.runDataCompare(ctx, spec, srcCfg, srcConn, tgtCfg, tgtConn, env)
		if err != nil {
			return RunResult{}, classifyCompareError(ctx, err)
		}
	}

	totalDiffs := schemaDiffs + dataDiffs
	env.Log.Log(LevelInfo, fmt.Sprintf("compare summary: total=%d (schema=%d, data=%d)", totalDiffs, schemaDiffs, dataDiffs))
	res := RunResult{
		Summary: RunSummary{
			Rows:       totalDiffs,
			Statements: uint32(min(schemaDiffs, math.MaxUint32)),
		},
	}
	if spec.GetNotifyOnDrift() {
		if totalDiffs > spec.GetDriftThreshold() {
			res.NotifyTitle = fmt.Sprintf("%s: drift detected (%s -> %s)", job.Name, srcCfg.Name, tgtCfg.Name)
			res.NotifyDetail = driftDetail(spec, schemaDiffs, dataDiffs, onlySource, onlyTarget, changed)
		} else {
			res.SuppressNotify = true
		}
	}
	return res, nil
}

func (r *compareRunner) lookupSide(ctx context.Context, id, role string) (connections.Connection, engine.Descriptor, bool, error) {
	conn, err := r.connections.Get(ctx, id)
	if err != nil {
		if errors.Is(err, connections.ErrNotFound) {
			return connections.Connection{}, engine.Descriptor{}, false, &RunError{Kind: ErrorMapping, Message: role + " connection no longer exists"}
		}
		return connections.Connection{}, engine.Descriptor{}, false, classifyRunError(ctx, err, role+" connection")
	}
	for _, d := range r.connections.Engines() {
		if d.ID == conn.EngineID {
			return conn, d, true, nil
		}
	}
	return conn, engine.Descriptor{}, false, nil
}

func sameTableTarget(p *queravuev1.TablePair, fallbackSrcDB, fallbackTgtDB string) bool {
	srcDB := p.GetSource().GetDatabase()
	if srcDB == "" {
		srcDB = fallbackSrcDB
	}
	tgtDB := p.GetTarget().GetDatabase()
	if tgtDB == "" {
		tgtDB = fallbackTgtDB
	}
	return strings.EqualFold(strings.TrimSpace(srcDB), strings.TrimSpace(tgtDB)) &&
		strings.EqualFold(strings.TrimSpace(p.GetSource().GetSchema()), strings.TrimSpace(p.GetTarget().GetSchema())) &&
		strings.EqualFold(strings.TrimSpace(p.GetSource().GetTable()), strings.TrimSpace(p.GetTarget().GetTable()))
}

func runSchemaCompare(ctx context.Context, family schemadiff.Family, srcConn engine.Conn, srcDB string, tgtConn engine.Conn, tgtDB string, env *RunEnv) (uint64, error) {
	srcSnap, err := readSchemaSnapshot(ctx, family, srcConn, srcDB)
	if err != nil {
		return 0, err
	}
	tgtSnap, err := readSchemaSnapshot(ctx, family, tgtConn, tgtDB)
	if err != nil {
		return 0, err
	}
	result := schemadiff.Diff(srcSnap, tgtSnap)
	count := uint64(len(result.Changes))
	env.Log.Log(LevelInfo, fmt.Sprintf(
		"schema compare: %d differences (by_kind=[%s], by_risk=[%s], not_migrated=%d, unsupported=[%s])",
		count,
		formatCountMap(changeKindCounts(result.Changes)),
		formatCountMap(result.CountByRisk()),
		len(result.NotMigrated),
		formatCountMap(result.Unsupported),
	))
	return count, nil
}

func readSchemaSnapshot(ctx context.Context, family schemadiff.Family, conn engine.Conn, database string) (*schemadiff.Snapshot, error) {
	if family == schemadiff.Mongo {
		cm, okCM := engine.As[engine.CollectionManager](conn)
		im, okIM := engine.As[engine.IndexManager](conn)
		if !okCM || !okIM {
			return nil, &RunError{Kind: ErrorUnsupported, Message: "connection cannot inspect Mongo collections and indexes"}
		}
		vm, _ := engine.As[engine.ValidationManager](conn)
		return schemadiff.ReadMongo(ctx, cm, im, vm, database)
	}
	ex, ok := engine.As[engine.Executor](conn)
	if !ok {
		return nil, &RunError{Kind: ErrorUnsupported, Message: "connection cannot execute schema queries"}
	}
	schema := ""
	if family == schemadiff.MySQL {
		schema = database
	}
	q := schemadiff.FromExecutor(ex)
	if err := schemadiff.CheckDatabaseAndSchema(ctx, q, family, database, schema); err != nil {
		var ne *schemadiff.NamespaceError
		if errors.As(err, &ne) {
			return nil, &RunError{Kind: ErrorMapping, Message: ne.Message}
		}
		return nil, err
	}
	return schemadiff.Read(ctx, q, family, schema)
}

func (r *compareRunner) runDataCompare(
	ctx context.Context,
	spec *queravuev1.CompareSpec,
	srcCfg connections.Connection,
	srcConn engine.Conn,
	tgtCfg connections.Connection,
	tgtConn engine.Conn,
	env *RunEnv,
) (totalDiffs, onlySource, onlyTarget, changed uint64, err error) {
	store, err := datadiff.CreateStore(ctx, r.stateDir, 0)
	if err != nil {
		return 0, 0, 0, 0, err
	}
	defer func() { _ = store.Close() }()

	pairs := make([]datacompare.Pair, 0, len(spec.GetPairs()))
	for _, pairSpec := range spec.GetPairs() {
		srcEP := compareEndpoint(srcCfg, srcConn, pairSpec.GetSource(), spec.GetSourceDatabase())
		tgtEP := compareEndpoint(tgtCfg, tgtConn, pairSpec.GetTarget(), spec.GetTargetDatabase())
		pair, err := datacompare.NewPair(ctx, pairSpec, srcEP, tgtEP)
		if err != nil {
			return 0, 0, 0, 0, err
		}
		pairs = append(pairs, pair)
	}

	for i, pair := range pairs {
		counts, err := datacompare.Run(ctx, store, uint32(i), pair, func(uint64, uint64) error {
			return ctx.Err()
		})
		if err != nil {
			return 0, 0, 0, 0, err
		}
		pairSpec := spec.GetPairs()[i]
		cov := pair.Coverage()
		env.Log.Log(LevelInfo, fmt.Sprintf(
			"data compare pair %d (%s -> %s): only_source=%d only_target=%d changed=%d same=%d (columns %d/%d)",
			i+1, pairSpec.GetSource().GetTable(), pairSpec.GetTarget().GetTable(),
			counts.OnlySource, counts.OnlyTarget, counts.Changed, counts.Same,
			cov.ColumnsCompared, cov.ColumnsTotal,
		))
		onlySource += counts.OnlySource
		onlyTarget += counts.OnlyTarget
		changed += counts.Changed
		totalDiffs += counts.OnlySource + counts.OnlyTarget + counts.Changed
	}
	return totalDiffs, onlySource, onlyTarget, changed, nil
}

func compareEndpoint(cfg connections.Connection, conn engine.Conn, ref *queravuev1.TableRef, fallbackDB string) datacompare.Endpoint {
	dialect, _ := sqldialect.Of(conn)
	table := proto.Clone(ref).(*queravuev1.TableRef)
	if table.Database == "" {
		table.Database = fallbackDB
	}
	ep := datacompare.Endpoint{
		EngineID: cfg.EngineID, Conn: conn, Dialect: dialect, Table: table, Production: cfg.Production,
		Begin: func(ctx context.Context) (context.Context, func(), error) { return ctx, func() {}, nil },
	}
	if cfg.Production {
		ep.Throttle = datacompare.NewThrottle(datacompare.DefaultProductionRowsPerSecond)
	}
	return ep
}

func classifyCompareError(ctx context.Context, err error) error {
	for _, target := range []error{datadiff.ErrKeyMissing, datadiff.ErrTypesNotComparable, datadiff.ErrUnmappedColumns, datadiff.ErrInvalid} {
		if errors.Is(err, target) {
			return &RunError{Kind: ErrorMapping, Message: err.Error()}
		}
	}
	if errors.Is(err, datadiff.ErrTooLarge) {
		return &RunError{Kind: ErrorConstraint, Message: "the data diff spill file exceeded its disk cap"}
	}
	if datacompare.IsUnsupported(err) {
		return &RunError{Kind: ErrorUnsupported, Message: err.Error()}
	}
	return classifyRunError(ctx, err, "compare")
}

func changeKindCounts(items []*queravuev1.SchemaChangeItem) map[string]uint64 {
	counts := map[string]uint64{}
	for _, item := range items {
		kind, _, _ := strings.Cut(item.GetId(), ":")
		if kind == "" {
			kind = "other"
		}
		counts[kind]++
	}
	return counts
}

func formatCountMap(m map[string]uint64) string {
	if len(m) == 0 {
		return "none"
	}
	keys := make([]string, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	parts := make([]string, 0, len(keys))
	for _, k := range keys {
		parts = append(parts, fmt.Sprintf("%s=%d", k, m[k]))
	}
	return strings.Join(parts, ", ")
}

func driftDetail(spec *queravuev1.CompareSpec, schemaDiffs, dataDiffs, onlySource, onlyTarget, changed uint64) string {
	var parts []string
	if spec.GetSchema() {
		parts = append(parts, fmt.Sprintf("%d schema diffs", schemaDiffs))
	}
	if spec.GetData() {
		parts = append(parts, fmt.Sprintf("%d data diffs (only_source=%d, only_target=%d, changed=%d)", dataDiffs, onlySource, onlyTarget, changed))
	}
	return strings.Join(parts, "; ")
}
