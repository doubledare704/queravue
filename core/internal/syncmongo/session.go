package syncmongo

import (
	"cmp"
	"context"
	"errors"
	"slices"
	"strings"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/engine"
	mongoengine "github.com/doubledare704/queravue/core/internal/engine/mongo"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Connections opens saved connections with their network and credential settings.
type Connections interface {
	OpenReleasing(context.Context, string) (engine.Conn, engine.Descriptor, func(), error)
}

// Session owns the source stream and the target write connection.
type Session struct {
	*Source
	Spec          changesource.Spec
	target        *mongo.Client
	pairs         map[changesource.Table]collectionPair
	replayDeletes bool
	reconcile     bool
}

type collectionPair struct {
	target changesource.Table
	spec   *v1.TablePair
}

type endpoint struct {
	client    *mongo.Client
	defaultDB string
	close     func()
}

func openEndpoint(ctx context.Context, conns Connections, id string) (endpoint, error) {
	conn, desc, release, err := conns.OpenReleasing(ctx, id)
	if err != nil {
		return endpoint{}, safeError(err)
	}
	closeConn := func() {
		_ = conn.Close()
		if release != nil {
			release()
		}
	}
	mc, ok := conn.(*mongoengine.Conn)
	if !ok || desc.ID != mongoengine.ID {
		closeConn()
		return endpoint{}, invalid("both connections must use MongoDB")
	}
	client, db, err := mc.SyncDatabase()
	if err != nil {
		closeConn()
		return endpoint{}, safeError(err)
	}
	return endpoint{client, db, closeConn}, nil
}

// Open resolves both saved MongoDB endpoints and validates the collection mapping.
func Open(ctx context.Context, conns Connections, spec *v1.SyncSpec) (*Session, error) {
	src, err := openEndpoint(ctx, conns, spec.GetSourceConnectionId())
	if err != nil {
		return nil, err
	}
	dst, err := openEndpoint(ctx, conns, spec.GetTargetConnectionId())
	if err != nil {
		src.close()
		return nil, err
	}
	s, err := newSession(src, dst, spec)
	if err != nil {
		dst.close()
		src.close()
		return nil, err
	}
	return s, nil
}

// Preflight checks server support for the selected reconciliation mode before copying.
func (s *Session) Preflight(ctx context.Context, spec changesource.Spec) (changesource.Report, error) {
	report, err := s.Source.Preflight(ctx, spec)
	if err != nil || !s.reconcile || !s.replayDeletes {
		return report, err
	}
	var build struct {
		Version []int `bson:"versionArray"`
	}
	if err := s.client.Database("admin").RunCommand(ctx, bson.D{{Key: "buildInfo", Value: 1}}).Decode(&build); err != nil {
		return report, safeError(err)
	}
	report.Checks = append(report.Checks, reconcileVersionCheck(build.Version))
	return report, nil
}

func reconcileVersionCheck(version []int) changesource.Check {
	return changesource.Check{
		Name:    "reconcile_version",
		Failed:  len(version) == 0 || version[0] < 6,
		Message: "Reconciling with delete replay requires MongoDB 6.0 or later on the source.",
		Fix:     "Upgrade the source or choose Copy mode or disable delete replay.",
	}
}

func newSession(src, dst endpoint, spec *v1.SyncSpec) (*Session, error) {
	s := &Session{Source: &Source{client: src.client, close: func() { dst.close(); src.close() }}, target: dst.client, pairs: make(map[changesource.Table]collectionPair), replayDeletes: spec.GetReplayDeletes(), reconcile: spec.GetInitialCopy() == v1.InitialCopyMode_INITIAL_COPY_MODE_RECONCILE}
	if len(spec.GetTables()) == 0 || len(spec.GetTables()) > 200 {
		return nil, invalid("select between one and 200 collections")
	}
	targets := make(map[changesource.Table]bool)
	for _, p := range spec.GetTables() {
		source := changesource.Table{Schema: cmp.Or(p.GetSource().GetDatabase(), src.defaultDB), Name: p.GetSource().GetTable()}
		target := changesource.Table{Schema: cmp.Or(p.GetTarget().GetDatabase(), dst.defaultDB, source.Schema), Name: cmp.Or(p.GetTarget().GetTable(), source.Name)}
		if source.Schema == "" || source.Name == "" || target.Schema == "" {
			return nil, invalid("a database and collection are required")
		}
		if _, ok := s.pairs[source]; ok || targets[target] {
			return nil, invalid("each collection may occur in only one pair")
		}
		if err := validateFields(p); err != nil {
			return nil, err
		}
		s.pairs[source] = collectionPair{target, p}
		targets[target] = true
		s.Spec.Tables = append(s.Spec.Tables, source)
	}
	s.verifyTarget = func(ctx context.Context, source replicaInfo) error {
		target, err := replica(ctx, s.target)
		if err != nil {
			return err
		}
		if target.SetName == "" {
			return invalid("the target must support replica-set transactions")
		}
		if source.SetName == target.SetName && slices.ContainsFunc(source.Hosts, func(host string) bool { return slices.Contains(target.Hosts, host) }) {
			for _, table := range s.Spec.Tables {
				if targets[table] {
					return invalid("source and target collections overlap on the same replica set")
				}
			}
		}
		return nil
	}
	return s, nil
}

func validateFields(p *v1.TablePair) error {
	if k := p.GetKeyColumns(); len(k) > 0 && !slices.Equal(k, []string{"_id"}) {
		return invalid("MongoDB uses _id as its sync key")
	}
	seen := make(map[string]bool)
	for from, to := range p.GetColumnMap() {
		if from == "" || to == "" || strings.ContainsRune(to, 0) || seen[to] || ((from == "_id") != (to == "_id")) || slices.Contains(p.GetIgnoredColumns(), from) || slices.Contains(p.GetIgnoredTargetColumns(), to) {
			return invalid("field mappings must be unique and preserve _id")
		}
		seen[to] = true
	}
	if slices.Contains(p.GetIgnoredColumns(), "_id") || slices.Contains(p.GetIgnoredTargetColumns(), "_id") {
		return invalid("_id cannot be ignored")
	}
	return nil
}

func invalid(msg string) error {
	return engine.Errorf(engine.KindInvalidConfig, mongoengine.ID, "sync", "%s", msg)
}

func safeError(err error) error {
	if err == nil {
		return nil
	}
	if errors.Is(err, context.Canceled) {
		return context.Canceled
	}
	if errors.Is(err, context.DeadlineExceeded) {
		return context.DeadlineExceeded
	}
	var server mongo.ServerError
	kind := engine.KindOf(err)
	if kind == engine.KindUnknown {
		kind = engine.ClassifyCommon(err)
	}
	switch {
	case errors.As(err, &server) && (server.HasErrorCode(286) || server.HasErrorCode(280) || server.HasErrorCode(260)):
		return changesource.ErrRecopyRequired
	case errors.As(err, &server) && (server.HasErrorCode(13) || server.HasErrorCode(18)):
		kind = engine.KindAuth
	case mongo.IsNetworkError(err):
		kind = engine.KindNetwork
	case mongo.IsTimeout(err):
		kind = engine.KindTimeout
	case kind == engine.KindUnknown:
		kind = engine.KindServer
	}
	return engine.Errorf(kind, mongoengine.ID, "sync", "MongoDB operation failed (%s)", kind)
}

func tableFilter(t changesource.Table) bson.D {
	return bson.D{{Key: "ns.db", Value: t.Schema}, {Key: "ns.coll", Value: t.Name}}
}
