package api

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strconv"
	"strings"

	"google.golang.org/protobuf/proto"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/schemadiff"
	"github.com/doubledare704/queravue/core/internal/schemamigrate"
	"github.com/doubledare704/queravue/core/internal/session"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

const schemaDiffPageSize = 200

type schemaDiff struct {
	source, target *schemadiff.Snapshot
	targetSide     *pb.CompareSide
	result         *schemadiff.Result
	options        *pb.SchemaDiffOptions
	connAllowsTx   bool
}

func (*schemaDiff) Close() error { return nil }

func (s *CompareService) schemaDiff(id string) (*schemaDiff, error) {
	h, err := s.diffs.get(id)
	if err != nil {
		return nil, err
	}
	d, ok := h.(*schemaDiff)
	if !ok {
		return nil, errors.New("diff is not a schema diff")
	}
	return d, nil
}

func (s *CompareService) openSide(ctx context.Context, side *pb.CompareSide) (*session.Session, *pb.CompareError) {
	if side.GetConnectionId() == "" {
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "a side needs a connection", "")
	}
	sess, err := s.sessions.Open(ctx, side.GetConnectionId())
	if err != nil {
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "cannot connect: "+err.Error(), "check the connection and try again")
	}
	if sess.Dialect == nil && !isMongoSchemaSession(sess) {
		s.sessions.Close(sess.ID)
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED, sess.Desc.DisplayName+" has no schema to compare", "")
	}
	return sess, nil
}

func (s *CompareService) readSnapshot(ctx context.Context, sess *session.Session, side *pb.CompareSide, opts *pb.SchemaDiffOptions) (*schemadiff.Snapshot, *pb.CompareError) {
	family, ok := schemadiff.FamilyOf(sess.Desc.Family)
	if !ok {
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED, sess.Desc.DisplayName+" cannot be schema-compared yet", "")
	}
	if family == schemadiff.Mongo {
		return s.readMongoSnapshot(ctx, sess, side, opts)
	}
	ex, hasExec := engine.As[engine.Executor](sess.Conn)
	if !hasExec {
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED, sess.Desc.DisplayName+" cannot be schema-compared yet", "")
	}
	name := side.GetSchema()
	if name == "" && family == schemadiff.MySQL {
		name = side.GetDatabase()
	}
	rctx, finish, err := beginSession(ctx, sess)
	if err != nil {
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, err.Error(), "")
	}
	defer finish()
	q := schemadiff.FromExecutor(ex)
	if cerr := s.checkSide(rctx, q, family, side, name); cerr != nil {
		return nil, cerr
	}
	snap, err := schemadiff.Read(rctx, q, family, name)
	if err != nil {
		s.log.Warn("schema diff: read catalog", "family", family, "err", err)
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "cannot read the schema", "check the connection and permissions")
	}
	narrow(snap, opts)
	return snap, nil
}

// checkSide refuses a database the connection is not open on and a schema that does not exist,
// so a wrong name never reads as an empty schema whose tables would all be dropped.
func (s *CompareService) checkSide(ctx context.Context, q schemadiff.Querier, family schemadiff.Family, side *pb.CompareSide, schemaName string) *pb.CompareError {
	err := schemadiff.CheckDatabaseAndSchema(ctx, q, family, side.GetDatabase(), schemaName)
	if err == nil {
		return nil
	}
	var ne *schemadiff.NamespaceError
	if errors.As(err, &ne) {
		return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, ne.Message, ne.Hint)
	}
	s.log.Warn("schema diff: check side", "family", family, "err", err)
	return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "cannot read the schema", "check the connection and permissions")
}

func narrow(snap *schemadiff.Snapshot, opts *pb.SchemaDiffOptions) {
	if opts == nil {
		return
	}
	if len(opts.GetTables()) > 0 {
		keep := snap.Tables[:0]
		for _, t := range snap.Tables {
			if slices.ContainsFunc(opts.GetTables(), func(n string) bool { return strings.EqualFold(n, t.Name) }) {
				keep = append(keep, t)
			}
		}
		snap.Tables = keep
	}
	for i := range snap.Tables {
		if !opts.GetIndexes() {
			snap.Tables[i].Indexes = nil
		}
		if !opts.GetConstraints() {
			snap.Tables[i].Uniques, snap.Tables[i].Checks, snap.Tables[i].ForeignKeys = nil, nil, nil
		}
	}
	if len(opts.GetTables()) > 0 && len(snap.Collections) > 0 {
		keep := snap.Collections[:0]
		for _, c := range snap.Collections {
			if slices.Contains(opts.GetTables(), c.Name) {
				keep = append(keep, c)
			}
		}
		snap.Collections = keep
	}
	for i := range snap.Collections {
		if !opts.GetIndexes() {
			snap.Collections[i].Indexes = nil
		}
		if !opts.GetConstraints() {
			snap.Collections[i].Validation = engine.ValidationRule{}
		}
	}
}

// StartSchemaDiff implements the RPC.
func (s *CompareService) StartSchemaDiff(req *pb.StartSchemaDiffRequest, stream pb.CompareService_StartSchemaDiffServer) error {
	send := func(ev *pb.StartSchemaDiffResponse) error { return stream.Send(ev) }
	fail := func(e *pb.CompareError) error {
		return send(&pb.StartSchemaDiffResponse{Event: &pb.StartSchemaDiffResponse_Error{Error: e}})
	}
	progress := func(step string) error {
		return send(&pb.StartSchemaDiffResponse{Event: &pb.StartSchemaDiffResponse_Progress{Progress: &pb.CompareProgress{Step: step}}})
	}
	ctx := stream.Context()
	var snaps [2]*schemadiff.Snapshot
	var targetConnAllowsTx bool
	for i, step := range []struct {
		label string
		side  *pb.CompareSide
	}{{"reading source catalog", req.GetSource()}, {"reading target catalog", req.GetTarget()}} {
		if err := progress(step.label); err != nil {
			return err
		}
		sess, cerr := s.openSide(ctx, step.side)
		if cerr != nil {
			return fail(cerr)
		}
		snap, cerr := s.readSnapshot(ctx, sess, step.side, req.GetOptions())
		targetConnAllowsTx = connAllowsTransactionalDDL(sess.Conn)
		s.sessions.Close(sess.ID)
		if cerr != nil {
			return fail(cerr)
		}
		snaps[i] = snap
	}
	if err := progress("comparing"); err != nil {
		return err
	}
	result := schemadiff.Diff(snaps[0], snaps[1])
	d := &schemaDiff{source: snaps[0], target: snaps[1], targetSide: req.GetTarget(), result: result, options: req.GetOptions(), connAllowsTx: targetConnAllowsTx}
	id := s.diffs.register(d)
	return send(&pb.StartSchemaDiffResponse{Event: &pb.StartSchemaDiffResponse_Summary{Summary: &pb.SchemaDiffSummary{
		DiffId: id, ChangeCount: uint64(len(result.Changes)), ByRisk: result.CountByRisk(),
		NotMigrated: result.NotMigrated, UnsupportedObjects: result.Unsupported,
	}}})
}

// GetSchemaDiff implements the RPC.
func (s *CompareService) GetSchemaDiff(_ context.Context, req *pb.GetSchemaDiffRequest) (*pb.GetSchemaDiffResponse, error) {
	d, err := s.schemaDiff(req.GetDiffId())
	if err != nil {
		return nil, err
	}
	offset := 0
	if tok := req.GetPageToken(); tok != "" {
		n, perr := strconv.Atoi(tok)
		if perr != nil || n < 0 {
			return &pb.GetSchemaDiffResponse{Error: compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "bad page token", "")}, nil
		}
		offset = n
	}
	all := d.result.Changes
	offset = min(offset, len(all))
	end := min(offset+schemaDiffPageSize, len(all))
	resp := &pb.GetSchemaDiffResponse{Changes: all[offset:end]}
	if end < len(all) {
		resp.NextPageToken = strconv.Itoa(end)
	}
	return resp, nil
}

func reverseUnsupported(dir pb.MigrationDirection) *pb.CompareError {
	if dir == pb.MigrationDirection_MIGRATION_DIRECTION_TARGET_TO_SOURCE {
		return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "only source to target migrations are built", "swap the sides and run the diff again")
	}
	return nil
}

func migrationError(err error) *pb.CompareError {
	var e *schemamigrate.Error
	if errors.As(err, &e) {
		return compareError(e.Kind, e.Message, e.Hint)
	}
	return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, err.Error(), "")
}

func (s *CompareService) currentTables(ctx context.Context, d *schemaDiff, sess *session.Session) func(string) *engine.TableDetails {
	inspector, ok := engine.As[engine.SchemaInspector](sess.Conn)
	if d.target.Family != schemadiff.SQLite || !ok {
		return d.target.TableDetails
	}
	return func(table string) *engine.TableDetails {
		details, err := inspector.DescribeTable(ctx, "", d.target.Schema, table)
		if err != nil {
			return d.target.TableDetails(table)
		}
		return &details
	}
}

type builtMigration struct {
	sel           *schemamigrate.Selection
	script        sqldialect.Script
	transactional bool
}

func (s *CompareService) build(ctx context.Context, d *schemaDiff, sess *session.Session, selected []string) (*builtMigration, error) {
	sel, err := schemamigrate.Close(d.result.Changes, selected)
	if err != nil {
		return nil, err
	}
	script, err := schemamigrate.Build(sess.Dialect, sel, schemamigrate.Source{Convert: changeFromProto, Current: s.currentTables(ctx, d, sess)})
	if err != nil {
		return nil, err
	}
	tx, warning := transactionalWith(d.connAllowsTx, script)
	if warning != "" {
		script.Warnings = append(script.Warnings, warning)
	}
	return &builtMigration{sel: sel, script: script, transactional: tx}, nil
}

// BuildMigration implements the RPC.
func (s *CompareService) BuildMigration(ctx context.Context, req *pb.BuildMigrationRequest) (*pb.BuildMigrationResponse, error) {
	d, err := s.schemaDiff(req.GetDiffId())
	if err != nil {
		return nil, err
	}
	if cerr := reverseUnsupported(req.GetDirection()); cerr != nil {
		return &pb.BuildMigrationResponse{Error: cerr}, nil
	}
	sess, cerr := s.openSide(ctx, d.targetSide)
	if cerr != nil {
		return &pb.BuildMigrationResponse{Error: cerr}, nil
	}
	defer s.sessions.Close(sess.ID)
	if d.target.Family == schemadiff.Mongo {
		return s.buildMongoMigration(ctx, d, sess, req.GetSelectedChangeIds()), nil
	}
	m, err := s.build(ctx, d, sess, req.GetSelectedChangeIds())
	if err != nil {
		return &pb.BuildMigrationResponse{Error: migrationError(err)}, nil
	}
	return &pb.BuildMigrationResponse{
		Statements: statementsToProto(m.script.Statements), Warnings: append(m.sel.Warnings, m.script.Warnings...),
		AddedChangeIds: m.sel.Added, Transactional: m.transactional,
	}, nil
}

// ApplyMigration implements the RPC.
func (s *CompareService) ApplyMigration(ctx context.Context, req *pb.ApplyMigrationRequest) (*pb.ApplyMigrationResponse, error) {
	d, err := s.schemaDiff(req.GetDiffId())
	if err != nil {
		return nil, err
	}
	fail := func(e *pb.CompareError) (*pb.ApplyMigrationResponse, error) {
		return &pb.ApplyMigrationResponse{Error: e}, nil
	}
	if cerr := reverseUnsupported(req.GetDirection()); cerr != nil {
		return fail(cerr)
	}
	sess, cerr := s.openSide(ctx, d.targetSide)
	if cerr != nil {
		return fail(cerr)
	}
	defer s.sessions.Close(sess.ID)
	if cerr := s.targetUnchanged(ctx, d, sess); cerr != nil {
		return fail(cerr)
	}
	if d.target.Family == schemadiff.Mongo {
		return s.applyMongoMigration(ctx, d, sess, req), nil
	}
	m, err := s.build(ctx, d, sess, req.GetSelectedChangeIds())
	if err != nil {
		return fail(migrationError(err))
	}
	total := uint64(len(m.script.Statements))
	production := isProduction(ctx, s.connections, d.targetSide.GetConnectionId())
	if err := schemamigrate.Review(m.sel, m.script, production, req.GetConfirmed(), req.GetAcknowledgedChangeIds()); err != nil {
		return &pb.ApplyMigrationResponse{Total: total, Error: migrationError(err)}, nil
	}
	ex, ok := engine.As[engine.Executor](sess.Conn)
	if !ok {
		return fail(compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED, "connection cannot execute statements", ""))
	}
	rctx, finish, err := beginSession(ctx, sess)
	if err != nil {
		return fail(compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, err.Error(), ""))
	}
	defer finish()
	executed, runErr := runStatements(rctx, s.history, sess, ex, m.script.Statements, m.transactional)
	if executed > 0 {
		s.invalidateTarget(d.targetSide.GetConnectionId())
	}
	resp := &pb.ApplyMigrationResponse{Executed: uint64(executed), Total: total}
	if runErr != nil {
		resp.Error = partialRunError(runErr, executed, total, m.transactional)
	}
	return resp, nil
}

func partialRunError(err error, executed uint32, total uint64, transactional bool) *pb.CompareError {
	reason := toAdminError(err).GetMessage()
	if transactional {
		return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSPECIFIED, "the migration failed and was rolled back: "+reason, "nothing was applied")
	}
	msg := fmt.Sprintf("statement %d of %d failed: %s", executed+1, total, reason)
	hint := "nothing was applied"
	if executed > 0 {
		hint = fmt.Sprintf("%d statements were applied and cannot be rolled back; run the diff again", executed)
	}
	return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSPECIFIED, msg, hint)
}

func (s *CompareService) targetUnchanged(ctx context.Context, d *schemaDiff, sess *session.Session) *pb.CompareError {
	current, cerr := s.readSnapshot(ctx, sess, d.targetSide, d.options)
	if cerr != nil {
		return cerr
	}
	now := schemadiff.Diff(d.source, current).Changes
	if !slices.EqualFunc(now, d.result.Changes, func(a, b *pb.SchemaChangeItem) bool { return proto.Equal(a, b) }) {
		return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFLICT, "the target changed since the diff", "run the diff again")
	}
	return nil
}

func (s *CompareService) invalidateTarget(connectionID string) {
	if s.cache == nil {
		return
	}
	for _, id := range s.sessions.IDsForConnection(connectionID) {
		s.cache.Invalidate(id, nil)
	}
}
