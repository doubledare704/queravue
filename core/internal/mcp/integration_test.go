//go:build integration

package mcp

import (
	"context"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/mongo"
	"github.com/doubledare704/queravue/core/internal/engine/mssql"
	"github.com/doubledare704/queravue/core/internal/engine/mysql"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
)

func env(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}

type liveBackend struct {
	rec  connections.Connection
	conn engine.Conn
	desc engine.Descriptor
}

func (b liveBackend) List(context.Context) ([]connections.Connection, error) {
	return []connections.Connection{b.rec}, nil
}
func (b liveBackend) Descriptor(string) (engine.Descriptor, bool) { return b.desc, true }
func (b liveBackend) Open(context.Context, string) (engine.Conn, func(), error) {
	return b.conn, func() {}, nil
}

func connectLive(t *testing.T, e engine.Engine, cfg engine.Config, secret string) engine.Conn {
	t.Helper()
	ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancel()
	c, err := e.Connect(ctx, cfg, engine.NewSecret(secret))
	if err != nil {
		t.Fatalf("connect %s: %v (docker compose -f dev/docker-compose.yml up -d --wait)", cfg.EngineID, err)
	}
	t.Cleanup(func() { _ = c.Close() })
	return c
}

func liveHarness(t *testing.T, e engine.Engine, conn engine.Conn, access connections.McpAccess) *harness {
	t.Helper()
	desc := e.Descriptor()
	b := liveBackend{rec: connections.Connection{ID: "live", Name: "live", EngineID: desc.ID, McpAccess: access}, conn: conn, desc: desc}
	h := &harness{t: t, audit: &bytesBuffer{}}
	h.session = connect(t, NewServer(Config{Backend: b, Audit: h.audit}), "integration")
	return h
}

func execute(t *testing.T, c engine.Conn, sql string) {
	t.Helper()
	ex, _ := engine.As[engine.Executor](c)
	if _, err := ex.Execute(context.Background(), engine.Statement{SQL: sql}, discard{}); err != nil {
		t.Fatalf("%s: %v", sql, err)
	}
}

type discard struct{}

func (discard) Columns([]engine.Column) error { return nil }
func (discard) Batch([][]engine.Value) error  { return nil }

func sqlScenario(t *testing.T, e engine.Engine, conn engine.Conn, access connections.McpAccess) {
	table := "qv_mcp_it_" + strconv.FormatInt(time.Now().UnixNano()%1e9, 36)
	execute(t, conn, "CREATE TABLE "+table+" (id INT PRIMARY KEY, note VARCHAR(100))")
	t.Cleanup(func() { execute(t, conn, "DROP TABLE "+table) })
	execute(t, conn, "INSERT INTO "+table+" VALUES (1, '"+canaryRow+"-1'), (2, '"+canaryRow+"-2'), (3, '"+canaryRow+"-3')")
	h := liveHarness(t, e, conn, access)

	out := decode[runQueryOut](t, h.call("run_query", map[string]any{"connection": "live", "sql": "SELECT note FROM " + table + " ORDER BY id"}))
	if out.RowCount != 3 || out.Rows[0][0] != canaryRow+"-1" {
		t.Fatalf("select: %+v", out)
	}
	for _, stmt := range []string{"DELETE FROM " + table, "UPDATE " + table + " SET note = 'x'", "DROP TABLE " + table, "SELECT 1; DELETE FROM " + table} {
		if got := errorKind(h.call("run_query", map[string]any{"connection": "live", "sql": stmt})); got != "NOT_READ_ONLY" {
			t.Errorf("%q: %q", stmt, got)
		}
	}
	count := decode[runQueryOut](t, h.call("run_query", map[string]any{"connection": "live", "sql": "SELECT count(*) FROM " + table}))
	if n, _ := count.Rows[0][0].(float64); n != 3 {
		t.Errorf("rows after the refused writes: %v", count.Rows)
	}
	described := decode[describeSchemaOut](t, h.call("describe_schema", map[string]any{"connection": "live", "pattern": table}))
	if len(described.Tables) != 1 || len(described.Tables[0].Columns) != 2 {
		t.Errorf("describe: %+v", described)
	}
	if _, ok := engine.As[engine.Explainer](conn); ok {
		res := h.call("explain_query", map[string]any{"connection": "live", "sql": "SELECT note FROM " + table})
		if res.IsError {
			t.Errorf("explain: %s", text(res))
		}
	}
	if strings.Contains(h.audit.String(), canaryRow) {
		t.Errorf("audit holds a row value:\n%s", h.audit.String())
	}
}

func TestIntegrationPostgres(t *testing.T) {
	e := postgres.New(postgres.VariantPostgres)
	conn := connectLive(t, e, engine.Config{EngineID: postgres.IDPostgres, Params: map[string]string{
		postgres.ParamHost: env("PG_HOST", "127.0.0.1"), postgres.ParamPort: env("PG_PORT", "5432"),
		postgres.ParamUser: env("PG_USER", "queravue"), postgres.ParamDatabase: env("PG_DB", "queravue"), postgres.ParamSSLMode: "disable",
	}}, env("PG_PASSWORD", "queravue"))
	sqlScenario(t, e, conn, connections.McpAccessRead)
}

func TestIntegrationMySQL(t *testing.T) {
	e := mysql.New(mysql.VariantMySQL)
	conn := connectLive(t, e, engine.Config{EngineID: mysql.IDMySQL, Params: map[string]string{
		mysql.ParamHost: env("MYSQL_HOST", "127.0.0.1"), mysql.ParamPort: env("MYSQL_PORT", "3306"),
		mysql.ParamUser: env("MYSQL_USER", "queravue"), mysql.ParamDatabase: env("MYSQL_DATABASE", "queravue"),
	}}, env("MYSQL_PASSWORD", "queravue"))
	sqlScenario(t, e, conn, connections.McpAccessRead)
}

func TestIntegrationSQLite(t *testing.T) {
	e := sqlite.New()
	conn := connectLive(t, e, engine.Config{EngineID: "sqlite", Params: map[string]string{
		sqlite.ParamPath: filepath.Join(t.TempDir(), "mcp.db"), sqlite.ParamCreateIfMissing: "true",
	}}, "")
	sqlScenario(t, e, conn, connections.McpAccessRead)
}

func TestIntegrationSQLServer(t *testing.T) {
	e := mssql.New()
	conn := connectLive(t, e, engine.Config{EngineID: mssql.ID, Params: map[string]string{
		mssql.ParamHost: env("MSSQL_HOST", "127.0.0.1"), mssql.ParamPort: env("MSSQL_PORT", "1433"),
		mssql.ParamUser: env("MSSQL_USER", "sa"), mssql.ParamDatabase: env("MSSQL_DB", "queravue"),
		mssql.ParamEncrypt: "required", mssql.ParamTrust: "true",
	}}, env("MSSQL_SA_PASSWORD", "Queravue_dev1"))
	denied := liveHarness(t, e, conn, connections.McpAccessRead)
	if got := errorKind(denied.call("run_query", map[string]any{"connection": "live", "sql": "SELECT 1 AS n"})); got != "READ_ONLY_UNAVAILABLE" {
		t.Errorf("READ as sa: %q", got)
	}
	sqlScenario(t, e, conn, connections.McpAccessReadWrite)
}

func TestIntegrationMongo(t *testing.T) {
	e := mongo.New(mongo.VariantMongoDB)
	conn := connectLive(t, e, engine.Config{EngineID: mongo.ID, Params: map[string]string{
		mongo.ParamHosts: env("MONGO_HOST", "127.0.0.1") + ":" + env("MONGO_PORT", "27017"), mongo.ParamReplicaSet: "rs0", mongo.ParamDirect: "false",
	}}, "")
	h := liveHarness(t, e, conn, connections.McpAccessRead)
	db := map[string]any{"connection": "live", "database": "queravue"}
	with := func(extra map[string]any) map[string]any {
		args := map[string]any{}
		for k, v := range db {
			args[k] = v
		}
		for k, v := range extra {
			args[k] = v
		}
		return args
	}
	out := decode[runQueryOut](t, h.call("run_query", with(map[string]any{"collection": "users", "command": "find", "filter": map[string]any{"active": true}})))
	if out.RowCount != 4 {
		t.Errorf("find: %+v", out)
	}
	out = decode[runQueryOut](t, h.call("run_query", with(map[string]any{"collection": "users", "command": "aggregate",
		"pipeline": []any{map[string]any{"$group": map[string]any{"_id": "$active", "n": map[string]any{"$sum": 1}}}}})))
	if out.RowCount != 2 {
		t.Errorf("aggregate: %+v", out)
	}
	out = decode[runQueryOut](t, h.call("run_query", with(map[string]any{"sql": "SELECT name FROM users WHERE active = true ORDER BY name"})))
	if out.RowCount != 4 || out.Rows[0][0] != "Ada Lovelace" {
		t.Errorf("sql mode: %+v", out)
	}
	for name, stage := range map[string]map[string]any{"$out": {"$out": "qv_mcp_it_out"}, "$merge": {"$merge": map[string]any{"into": "qv_mcp_it_out"}}} {
		if got := errorKind(h.call("run_query", with(map[string]any{"collection": "users", "command": "aggregate", "pipeline": []any{stage}}))); got != "NOT_READ_ONLY" {
			t.Errorf("%s: %q", name, got)
		}
	}
	if collections, err := conn.(engine.SchemaInspector).ListObjects(t.Context(), "queravue", ""); err != nil {
		t.Fatal(err)
	} else {
		for _, c := range collections {
			if c.Name == "qv_mcp_it_out" {
				t.Error("a refused $out created a collection")
			}
		}
	}
	described := decode[describeSchemaOut](t, h.call("describe_schema", with(map[string]any{"pattern": "users"})))
	if len(described.Tables) == 0 {
		t.Errorf("describe: %+v", described)
	}
}
