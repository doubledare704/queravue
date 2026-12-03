//go:build integration

package tasks_test

import (
	"context"
	"os"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/mongo"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func envOr(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}

func newPostgresFixture(t *testing.T) *scriptFixture {
	t.Helper()
	eng := postgres.New(postgres.VariantPostgres)
	params := map[string]string{
		postgres.ParamHost: envOr("PG_HOST", "127.0.0.1"), postgres.ParamPort: envOr("PG_PORT", "5432"),
		postgres.ParamUser: envOr("PG_USER", "queravue"), postgres.ParamDatabase: envOr("PG_DB", "queravue"),
		postgres.ParamSSLMode: "disable",
	}
	conns := &fakeConnections{desc: eng.Descriptor()}
	conns.open = func(ctx context.Context) (engine.Conn, error) {
		return eng.Connect(ctx, engine.Config{EngineID: postgres.IDPostgres, Params: params}, engine.NewSecret(envOr("PG_PASSWORD", "queravue")))
	}
	files := &fakeFiles{}
	return &scriptFixture{t: t, conns: conns, files: files, run: tasks.NewScriptRunner(conns, files)}
}

func TestIntegrationPostgresScript(t *testing.T) {
	f := newPostgresFixture(t)
	ctx := context.Background()
	t.Cleanup(func() { _, _, _ = f.runJob(ctx, inlineJob("DROP TABLE IF EXISTS qv_script_t", true)) })
	script := "DROP TABLE IF EXISTS qv_script_t; CREATE TABLE qv_script_t (id int); INSERT INTO qv_script_t VALUES (1), (2); SELECT * FROM qv_script_t"
	res, _, err := f.runJob(ctx, inlineJob(script, true))
	if err != nil || res.Summary.Statements != 4 || f.countRows("qv_script_t") != 2 {
		t.Fatalf("res = %+v, err = %v", res, err)
	}
	_, _, err = f.runJob(ctx, inlineJob("SELECT 1; DELETE FROM qv_script_t", false))
	wantRunError(t, err, tasks.ErrorWriteNotAllowed)
	if f.countRows("qv_script_t") != 2 {
		t.Fatal("the blocked write ran")
	}
	f.conns.setProduction(true)
	_, _, err = f.runJob(ctx, inlineJob("DELETE FROM qv_script_t", true))
	wantRunError(t, err, tasks.ErrorConfirmationRequired)
}

func TestIntegrationMongoScript(t *testing.T) {
	eng := mongo.New(mongo.VariantMongoDB)
	cfg := engine.Config{EngineID: mongo.ID, Params: map[string]string{
		mongo.ParamHosts:      envOr("MONGO_HOST", "127.0.0.1") + ":" + envOr("MONGO_PORT", "27017"),
		mongo.ParamReplicaSet: "rs0", mongo.ParamDirect: "false", mongo.ParamDatabase: "qv_script_test",
	}}
	conns := &fakeConnections{desc: eng.Descriptor(), database: "qv_script_test"}
	conns.open = func(ctx context.Context) (engine.Conn, error) { return eng.Connect(ctx, cfg, engine.Secret{}) }
	f := &scriptFixture{t: t, conns: conns, files: &fakeFiles{}, run: tasks.NewScriptRunner(conns, &fakeFiles{})}
	ctx := context.Background()
	t.Cleanup(func() { _, _, _ = f.runJob(ctx, inlineJob("db.items.drop()", true)) })
	if _, _, err := f.runJob(ctx, inlineJob("db.items.insertOne({a: 1}); db.items.find()", true)); err != nil {
		t.Fatal(err)
	}
	_, _, err := f.runJob(ctx, inlineJob("db.items.insertOne({a: 2})", false))
	wantRunError(t, err, tasks.ErrorWriteNotAllowed)
}
