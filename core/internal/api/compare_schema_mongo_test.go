package api_test

import (
	"context"
	"errors"
	"maps"
	"slices"
	"strings"
	"sync"
	"testing"

	"github.com/doubledare704/queravue/core/internal/api"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/schema"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/session"
)

type fakeMongoDB struct {
	mu          sync.Mutex
	collections map[string]engine.CollectionSpec
	indexes     map[string][]engine.IndexSpec
	validators  map[string]engine.ValidationRule
	failIndex   string
}

func newFakeMongoDB() *fakeMongoDB {
	return &fakeMongoDB{
		collections: map[string]engine.CollectionSpec{},
		indexes:     map[string][]engine.IndexSpec{},
		validators:  map[string]engine.ValidationRule{},
	}
}

type fakeMongoConn struct {
	db *fakeMongoDB
}

func (*fakeMongoConn) Ping(context.Context) error { return nil }
func (*fakeMongoConn) ServerInfo(context.Context) (engine.ServerInfo, error) {
	return engine.ServerInfo{Product: "MongoDB"}, nil
}
func (*fakeMongoConn) Close() error { return nil }

func (c *fakeMongoConn) ListCollections(_ context.Context, _ string) ([]engine.CollectionSpec, error) {
	c.db.mu.Lock()
	defer c.db.mu.Unlock()
	out := make([]engine.CollectionSpec, 0, len(c.db.collections))
	for _, s := range c.db.collections {
		out = append(out, s)
	}
	slices.SortFunc(out, func(a, b engine.CollectionSpec) int { return strings.Compare(a.Name, b.Name) })
	return out, nil
}

func (c *fakeMongoConn) CreateCollection(_ context.Context, db, coll string, dryRun bool) (string, error) {
	stmt := "db.getSiblingDB(" + db + ").createCollection(" + coll + ")"
	if dryRun {
		return stmt, nil
	}
	c.db.mu.Lock()
	defer c.db.mu.Unlock()
	c.db.collections[coll] = engine.CollectionSpec{Name: coll, Type: engine.ObjectTypeCollection}
	return stmt, nil
}

func (c *fakeMongoConn) DropCollection(_ context.Context, db, coll string, dryRun bool) (string, error) {
	stmt := "db.getSiblingDB(" + db + ").getCollection(" + coll + ").drop()"
	if dryRun {
		return stmt, nil
	}
	c.db.mu.Lock()
	defer c.db.mu.Unlock()
	delete(c.db.collections, coll)
	delete(c.db.indexes, coll)
	delete(c.db.validators, coll)
	return stmt, nil
}

func (c *fakeMongoConn) ListIndexes(_ context.Context, _, _, coll string) ([]engine.IndexInfo, error) {
	c.db.mu.Lock()
	defer c.db.mu.Unlock()
	out := []engine.IndexInfo{{IsPrimary: true, Spec: engine.IndexSpec{Name: "_id_", Keys: []engine.IndexKey{{Name: "_id"}}}}}
	for _, ix := range c.db.indexes[coll] {
		out = append(out, engine.IndexInfo{Spec: ix})
	}
	return out, nil
}

func (c *fakeMongoConn) CreateIndex(_ context.Context, db, _, coll string, spec engine.IndexSpec, dryRun bool) (string, string, error) {
	stmt := "db.getSiblingDB(" + db + ").getCollection(" + coll + ").createIndex(" + spec.Name + ")"
	if dryRun {
		return stmt, spec.Name, nil
	}
	c.db.mu.Lock()
	defer c.db.mu.Unlock()
	if c.db.failIndex == spec.Name {
		return stmt, "", errors.New("duplicate key")
	}
	spec.Options = maps.Clone(spec.Options)
	c.db.indexes[coll] = append(c.db.indexes[coll], spec)
	return stmt, spec.Name, nil
}

func (c *fakeMongoConn) DropIndex(_ context.Context, db, _, coll, name string, dryRun bool) (string, error) {
	stmt := "db.getSiblingDB(" + db + ").getCollection(" + coll + ").dropIndex(" + name + ")"
	if dryRun {
		return stmt, nil
	}
	c.db.mu.Lock()
	defer c.db.mu.Unlock()
	c.db.indexes[coll] = slices.DeleteFunc(c.db.indexes[coll], func(ix engine.IndexSpec) bool { return ix.Name == name })
	return stmt, nil
}

func (c *fakeMongoConn) GetValidation(_ context.Context, _, coll string) (engine.ValidationRule, error) {
	c.db.mu.Lock()
	defer c.db.mu.Unlock()
	return c.db.validators[coll], nil
}

func (c *fakeMongoConn) SetValidation(_ context.Context, db, coll string, rule engine.ValidationRule, dryRun bool) (string, error) {
	stmt := "db.getSiblingDB(" + db + ").runCommand(collMod:" + coll + ")"
	if dryRun {
		return stmt, nil
	}
	c.db.mu.Lock()
	defer c.db.mu.Unlock()
	if rule.Validator == "" {
		delete(c.db.validators, coll)
	} else {
		c.db.validators[coll] = rule
	}
	return stmt, nil
}

type fakeMongoOpener map[string]*fakeMongoDB

func (o fakeMongoOpener) Open(_ context.Context, id string) (engine.Conn, engine.Descriptor, error) {
	return &fakeMongoConn{db: o[id]}, engine.Descriptor{ID: "mongodb", DisplayName: "MongoDB", Family: "mongodb"}, nil
}

func mongoCompareSetup(t *testing.T, prod bool, src, tgt *fakeMongoDB) (compareEnv, *schema.Cache) {
	t.Helper()
	mgr := session.NewManager(fakeMongoOpener{"src": src, "tgt": tgt})
	t.Cleanup(mgr.Shutdown)
	hist, err := history.NewStore(":memory:", 100, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = hist.Close() })
	reg, err := engine.NewRegistry()
	if err != nil {
		t.Fatal(err)
	}
	store := connections.NewFileStore(t.TempDir())
	_ = store.Save([]connections.Connection{
		{ID: "src", Name: "S", EngineID: "mongodb"},
		{ID: "tgt", Name: "T", EngineID: "mongodb", Production: prod},
	})
	cache := schema.NewCache()
	svc := api.NewCompareService(mgr, connections.NewService(reg, store, secrets.NewMemory()), hist, cache, nil)
	return compareEnv{svc: svc, history: hist, target: "tgt", sessions: mgr}, cache
}

func TestCompareSchemaMongoApplyThenRediffIsEmpty(t *testing.T) {
	src := newFakeMongoDB()
	src.collections["orders"] = engine.CollectionSpec{Name: "orders", Type: engine.ObjectTypeCollection}
	src.collections["users"] = engine.CollectionSpec{Name: "users", Type: engine.ObjectTypeCollection}
	src.collections["summary"] = engine.CollectionSpec{Name: "summary", Type: engine.ObjectTypeView}
	src.indexes["orders"] = []engine.IndexSpec{{Name: "cust_1", Keys: []engine.IndexKey{{Name: "customerId"}}}}
	src.indexes["users"] = []engine.IndexSpec{{Name: "email_1", Keys: []engine.IndexKey{{Name: "email"}}, Unique: true}}
	src.validators["orders"] = engine.ValidationRule{Validator: `{"$jsonSchema":{"required":["customerId"]}}`, Level: "strict", Action: "error"}

	tgt := newFakeMongoDB()
	tgt.collections["users"] = engine.CollectionSpec{Name: "users", Type: engine.ObjectTypeCollection}
	tgt.collections["legacy"] = engine.CollectionSpec{Name: "legacy", Type: engine.ObjectTypeCollection}
	tgt.indexes["users"] = []engine.IndexSpec{{Name: "email_1", Keys: []engine.IndexKey{{Name: "email"}}, Unique: false}}
	tgt.validators["users"] = engine.ValidationRule{Validator: `{"$jsonSchema":{"bsonType":"object"}}`, Level: "strict", Action: "error"}

	env, _ := mongoCompareSetup(t, false, src, tgt)
	ctx := context.Background()
	diff := func() *pb.SchemaDiffSummary {
		stream := &diffStream{ctx: ctx}
		req := &pb.StartSchemaDiffRequest{
			Source:  &pb.CompareSide{ConnectionId: "src", Database: "app"},
			Target:  &pb.CompareSide{ConnectionId: "tgt", Database: "app"},
			Options: &pb.SchemaDiffOptions{Indexes: true, Constraints: true},
		}
		if err := env.svc.StartSchemaDiff(req, stream); err != nil {
			t.Fatal(err)
		}
		last := stream.events[len(stream.events)-1]
		if last.GetError() != nil {
			t.Fatalf("diff failed: %v", last.GetError())
		}
		return last.GetSummary()
	}

	summary := diff()
	if !slices.Equal(summary.GetNotMigrated(), []string{"view summary (source only)"}) {
		t.Errorf("NotMigrated = %v", summary.GetNotMigrated())
	}
	ids := env.changeIDs(t, summary.GetDiffId())
	preview, err := env.svc.BuildMigration(ctx, &pb.BuildMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: ids})
	if err != nil || preview.GetError() != nil {
		t.Fatalf("BuildMigration: %v %v", err, preview.GetError())
	}
	if preview.GetTransactional() || len(preview.GetStatements()) == 0 {
		t.Fatalf("preview = %+v", preview)
	}

	refused, _ := env.svc.ApplyMigration(ctx, &pb.ApplyMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: ids})
	if refused.GetError().GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED {
		t.Fatalf("unconfirmed destructive apply = %+v", refused)
	}

	applied, err := env.svc.ApplyMigration(ctx, &pb.ApplyMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: ids, Confirmed: true})
	if err != nil || applied.GetError() != nil || applied.GetExecuted() != applied.GetTotal() {
		t.Fatalf("ApplyMigration = %+v, err=%v", applied, err)
	}
	if again := diff(); again.GetChangeCount() != 0 {
		t.Fatalf("re-diff not empty: %v", env.changeIDs(t, again.GetDiffId()))
	}
	entries, _, _ := env.history.List(ctx, "", "", 50, 0)
	if len(entries) < len(preview.GetStatements()) {
		t.Errorf("history entries = %d, want >= %d", len(entries), len(preview.GetStatements()))
	}
}

func TestCompareSchemaMongoProductionAndPartialRun(t *testing.T) {
	src := newFakeMongoDB()
	src.collections["orders"] = engine.CollectionSpec{Name: "orders", Type: engine.ObjectTypeCollection}
	src.indexes["orders"] = []engine.IndexSpec{{Name: "fail_ix", Keys: []engine.IndexKey{{Name: "code"}}, Unique: true}}

	tgt := newFakeMongoDB()
	tgt.failIndex = "fail_ix"

	env, _ := mongoCompareSetup(t, true, src, tgt)
	ctx := context.Background()
	stream := &diffStream{ctx: ctx}
	_ = env.svc.StartSchemaDiff(&pb.StartSchemaDiffRequest{
		Source:  &pb.CompareSide{ConnectionId: "src", Database: "app"},
		Target:  &pb.CompareSide{ConnectionId: "tgt", Database: "app"},
		Options: &pb.SchemaDiffOptions{Indexes: true, Constraints: true},
	}, stream)
	summary := stream.events[len(stream.events)-1].GetSummary()
	ids := env.changeIDs(t, summary.GetDiffId())

	refused, _ := env.svc.ApplyMigration(ctx, &pb.ApplyMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: []string{"create_collection:orders"}})
	if refused.GetError().GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED {
		t.Fatalf("production safe change without confirm = %+v", refused)
	}

	partial, _ := env.svc.ApplyMigration(ctx, &pb.ApplyMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: ids, Confirmed: true})
	if partial.GetExecuted() != 1 || partial.GetTotal() != 2 || partial.GetError() == nil {
		t.Fatalf("partial = %+v, want executed=1 total=2 with error", partial)
	}
	if !strings.Contains(partial.GetError().GetHint(), "cannot be rolled back") {
		t.Errorf("hint = %q", partial.GetError().GetHint())
	}
}
