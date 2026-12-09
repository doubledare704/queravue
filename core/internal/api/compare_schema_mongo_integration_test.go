//go:build integration

package api_test

import (
	"context"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/api"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/mongo"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/schema"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/session"
)

func openMongoIntegration(t *testing.T) (compareEnv, *mongo.Conn, string, string) {
	t.Helper()
	ctx := context.Background()
	e := mongo.New(mongo.VariantMongoDB)
	cfg := engine.Config{
		EngineID: mongo.ID,
		Params: map[string]string{
			mongo.ParamHosts:      "127.0.0.1:27017",
			mongo.ParamReplicaSet: "rs0",
			mongo.ParamDatabase:   "queravue",
		},
	}
	conn, err := e.Connect(ctx, cfg, engine.Secret{})
	if err != nil {
		t.Skipf("mongo not reachable: %v", err)
	}
	mc := conn.(*mongo.Conn)
	t.Cleanup(func() { _ = mc.Close() })

	srcDB, tgtDB := "qv_cmp_src_mongo", "qv_cmp_tgt_mongo"
	dropDB := func(db string) {
		specs, err := mc.ListCollections(ctx, db)
		if err != nil {
			return
		}
		for _, s := range specs {
			if !strings.HasPrefix(s.Name, "system.") {
				_, _ = mc.DropCollection(ctx, db, s.Name, false)
			}
		}
	}
	dropDB(srcDB)
	dropDB(tgtDB)
	t.Cleanup(func() {
		dropDB(srcDB)
		dropDB(tgtDB)
	})

	mgr := session.NewManager(funcOpener(func(ctx context.Context) (engine.Conn, engine.Descriptor, error) {
		c, err := e.Connect(ctx, cfg, engine.Secret{})
		return c, e.Descriptor(), err
	}))
	t.Cleanup(mgr.Shutdown)
	hist, err := history.NewStore(":memory:", 100, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = hist.Close() })
	reg, err := engine.NewRegistry(e)
	if err != nil {
		t.Fatal(err)
	}
	store := connections.NewFileStore(t.TempDir())
	_ = store.Save([]connections.Connection{
		{ID: "src", Name: "S", EngineID: mongo.ID},
		{ID: "tgt", Name: "T", EngineID: mongo.ID},
	})
	svc := api.NewCompareService(mgr, connections.NewService(reg, store, secrets.NewMemory()), hist, schema.NewCache(), nil)
	return compareEnv{svc: svc, history: hist, target: "tgt", sessions: mgr}, mc, srcDB, tgtDB
}

func TestIntegration_CompareSchema_Mongo_ApplyThenRediffIsEmpty(t *testing.T) {
	env, mc, srcDB, tgtDB := openMongoIntegration(t)
	ctx := context.Background()

	// Seed source: orders (new collection + index + validator), users (unique index + changed validator), view.
	if _, err := mc.CreateCollection(ctx, srcDB, "orders", false); err != nil {
		t.Fatal(err)
	}
	if _, _, err := mc.CreateIndex(ctx, srcDB, "", "orders", engine.IndexSpec{
		Name: "customer_total",
		Keys: []engine.IndexKey{{Name: "customerId", Kind: engine.IndexKeyAscending}, {Name: "total", Kind: engine.IndexKeyDescending}},
	}, false); err != nil {
		t.Fatal(err)
	}
	if _, err := mc.SetValidation(ctx, srcDB, "orders", engine.ValidationRule{
		Validator: `{"$jsonSchema":{"bsonType":"object","required":["customerId"]}}`,
		Level:     "strict",
		Action:    "error",
	}, false); err != nil {
		t.Fatal(err)
	}
	if _, err := mc.CreateCollection(ctx, srcDB, "users", false); err != nil {
		t.Fatal(err)
	}
	if _, _, err := mc.CreateIndex(ctx, srcDB, "", "users", engine.IndexSpec{
		Name:             "email_unique",
		Keys:             []engine.IndexKey{{Name: "email", Kind: engine.IndexKeyAscending}},
		Unique:           true,
		PartialPredicate: `{"active":true}`,
	}, false); err != nil {
		t.Fatal(err)
	}
	if _, err := mc.SetValidation(ctx, srcDB, "users", engine.ValidationRule{
		Validator: `{"$jsonSchema":{"bsonType":"object","required":["email"]}}`,
		Level:     "moderate",
		Action:    "warn",
	}, false); err != nil {
		t.Fatal(err)
	}
	if _, err := mc.RunCommand(ctx, srcDB, `{"create":"active_users","viewOn":"users","pipeline":[{"$match":{"active":true}}]}`); err != nil {
		t.Fatal(err)
	}

	// Seed target: users (non-unique email_unique, old validator), legacy (dropped), old_val (validator removed).
	if _, err := mc.CreateCollection(ctx, tgtDB, "users", false); err != nil {
		t.Fatal(err)
	}
	if _, _, err := mc.CreateIndex(ctx, tgtDB, "", "users", engine.IndexSpec{
		Name: "email_unique",
		Keys: []engine.IndexKey{{Name: "email", Kind: engine.IndexKeyAscending}},
	}, false); err != nil {
		t.Fatal(err)
	}
	if _, err := mc.SetValidation(ctx, tgtDB, "users", engine.ValidationRule{
		Validator: `{"$jsonSchema":{"bsonType":"object"}}`,
		Level:     "strict",
		Action:    "error",
	}, false); err != nil {
		t.Fatal(err)
	}
	if _, err := mc.CreateCollection(ctx, tgtDB, "legacy", false); err != nil {
		t.Fatal(err)
	}
	if _, err := mc.CreateCollection(ctx, srcDB, "old_val", false); err != nil {
		t.Fatal(err)
	}
	if _, err := mc.CreateCollection(ctx, tgtDB, "old_val", false); err != nil {
		t.Fatal(err)
	}
	if _, err := mc.SetValidation(ctx, tgtDB, "old_val", engine.ValidationRule{
		Validator: `{"$jsonSchema":{"bsonType":"object"}}`,
		Level:     "strict",
		Action:    "error",
	}, false); err != nil {
		t.Fatal(err)
	}

	diff := func() *pb.SchemaDiffSummary {
		stream := &diffStream{ctx: ctx}
		err := env.svc.StartSchemaDiff(&pb.StartSchemaDiffRequest{
			Source:  &pb.CompareSide{ConnectionId: "src", Database: srcDB},
			Target:  &pb.CompareSide{ConnectionId: "tgt", Database: tgtDB},
			Options: &pb.SchemaDiffOptions{Indexes: true, Constraints: true},
		}, stream)
		if err != nil {
			t.Fatal(err)
		}
		last := stream.events[len(stream.events)-1]
		if last.GetError() != nil {
			t.Fatalf("diff failed: %v", last.GetError())
		}
		return last.GetSummary()
	}

	summary := diff()
	if summary.GetChangeCount() == 0 {
		t.Fatal("expected differences before apply")
	}
	if len(summary.GetNotMigrated()) != 1 || !strings.Contains(summary.GetNotMigrated()[0], "active_users") {
		t.Errorf("NotMigrated = %v", summary.GetNotMigrated())
	}
	ids := env.changeIDs(t, summary.GetDiffId())
	preview, err := env.svc.BuildMigration(ctx, &pb.BuildMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: ids})
	if err != nil || preview.GetError() != nil || preview.GetTransactional() {
		t.Fatalf("BuildMigration = %+v, err=%v", preview, err)
	}
	applied, err := env.svc.ApplyMigration(ctx, &pb.ApplyMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: ids, Confirmed: true})
	if err != nil || applied.GetError() != nil || applied.GetExecuted() != applied.GetTotal() {
		t.Fatalf("ApplyMigration = %+v, err=%v", applied, err)
	}
	if again := diff(); again.GetChangeCount() != 0 {
		t.Fatalf("re-diff not empty: %v", env.changeIDs(t, again.GetDiffId()))
	}
}

func TestIntegration_CompareSchema_Mongo_FailureReporting(t *testing.T) {
	env, mc, srcDB, tgtDB := openMongoIntegration(t)
	ctx := context.Background()

	if _, err := mc.CreateCollection(ctx, srcDB, "extra", false); err != nil {
		t.Fatal(err)
	}
	if _, err := mc.CreateCollection(ctx, srcDB, "users", false); err != nil {
		t.Fatal(err)
	}
	if _, _, err := mc.CreateIndex(ctx, srcDB, "", "users", engine.IndexSpec{
		Name:   "email_unique",
		Keys:   []engine.IndexKey{{Name: "email", Kind: engine.IndexKeyAscending}},
		Unique: true,
	}, false); err != nil {
		t.Fatal(err)
	}

	if _, err := mc.CreateCollection(ctx, tgtDB, "users", false); err != nil {
		t.Fatal(err)
	}
	if _, err := mc.Insert(ctx, tgtDB, "users", []engine.Document{`{"email":"dup@example.com"}`, `{"email":"dup@example.com"}`}, engine.WriteOptions{}); err != nil {
		t.Fatal(err)
	}

	stream := &diffStream{ctx: ctx}
	if err := env.svc.StartSchemaDiff(&pb.StartSchemaDiffRequest{
		Source:  &pb.CompareSide{ConnectionId: "src", Database: srcDB},
		Target:  &pb.CompareSide{ConnectionId: "tgt", Database: tgtDB},
		Options: &pb.SchemaDiffOptions{Indexes: true, Constraints: true},
	}, stream); err != nil {
		t.Fatal(err)
	}
	summary := stream.events[len(stream.events)-1].GetSummary()
	resp, _ := env.svc.ApplyMigration(ctx, &pb.ApplyMigrationRequest{
		DiffId: summary.GetDiffId(), SelectedChangeIds: env.changeIDs(t, summary.GetDiffId()), Confirmed: true,
	})
	if resp.GetError() == nil {
		t.Fatalf("duplicate emails must fail the unique index: %+v", resp)
	}
	if resp.GetExecuted() == 0 || resp.GetExecuted() >= resp.GetTotal() {
		t.Errorf("partial run must report 0 < executed < total, got %d of %d", resp.GetExecuted(), resp.GetTotal())
	}
	if !strings.Contains(resp.GetError().GetHint(), "cannot be rolled back") {
		t.Errorf("hint = %q", resp.GetError().GetHint())
	}
}
