//go:build integration

package tilerun

import (
	"context"
	"os"
	"runtime"
	"strconv"
	"testing"
	"time"

	"google.golang.org/protobuf/proto"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/mongo"
	"github.com/doubledare704/queravue/core/internal/engine/mssql"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

func env(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}

func connectTo(t *testing.T, e engine.Engine, cfg engine.Config, secret string) engine.Conn {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	c, err := e.Connect(ctx, cfg, engine.NewSecret(secret))
	if err != nil {
		t.Fatalf("connect %s: %v (docker compose -f dev/docker-compose.yml up -d --wait)", cfg.EngineID, err)
	}
	t.Cleanup(func() { _ = c.Close() })
	return c
}

func mustExecute(t *testing.T, c engine.Conn, sql string) {
	t.Helper()
	ex, _ := engine.As[engine.Executor](c)
	if _, err := ex.Execute(context.Background(), engine.Statement{SQL: sql}, newCappedSink(generous())); err != nil {
		t.Fatalf("%s: %v", sql, err)
	}
}

func TestIntegrationPostgresProductionTile(t *testing.T) {
	c := connectTo(t, postgres.New(postgres.VariantPostgres), engine.Config{EngineID: postgres.IDPostgres, Params: map[string]string{
		postgres.ParamHost: env("PG_HOST", "127.0.0.1"), postgres.ParamPort: env("PG_PORT", "5432"),
		postgres.ParamUser: env("PG_USER", "queravue"), postgres.ParamDatabase: env("PG_DB", "queravue"), postgres.ParamSSLMode: "disable",
	}}, env("PG_PASSWORD", "queravue"))
	suffix := strconv.FormatInt(time.Now().UnixNano()%1e9, 36)
	table, fn := "qv_tile_it_"+suffix, "qv_tile_it_write_"+suffix
	mustExecute(t, c, "CREATE TABLE "+table+" (n INT)")
	t.Cleanup(func() { mustExecute(t, c, "DROP TABLE "+table) })
	mustExecute(t, c, "CREATE FUNCTION "+fn+"() RETURNS int LANGUAGE plpgsql AS $$ BEGIN INSERT INTO "+table+" VALUES (1); RETURN 1; END $$")
	t.Cleanup(func() { mustExecute(t, c, "DROP FUNCTION "+fn+"()") })
	tg := Target{Conn: c, Lexer: sqlsplit.Postgres, DialectID: "postgres", Production: true}
	run := func(sql string, b Bounds) (*queravuev1.ChartData, *queravuev1.DashboardError) {
		return RunSQL(context.Background(), tg, sql, b)
	}

	if data, failure := run("SELECT generate_series(1, 6000) AS n", generous()); failure != nil || len(data.GetRows()) != 5000 || !data.GetTruncated() {
		t.Fatalf("capped read: %v %v", failure, data.GetTruncated())
	}
	if _, failure := run("SELECT "+fn+"()", generous()); failure.GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_QUERY_FAILED {
		t.Errorf("writing function: %v", failure)
	}
	if _, failure := run("SELECT pg_terminate_backend(pg_backend_pid())", generous()); failure.GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_READ_ONLY {
		t.Errorf("deny list: %v", failure)
	}
	short := Bounds{Rows: 10, Bytes: 1 << 20, Timeout: time.Second}
	if _, failure := run("SELECT pg_sleep(10)", short); failure.GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_TIMEOUT {
		t.Errorf("timeout: %v", failure)
	}
	data, failure := run("SELECT count(*) FROM "+table, generous())
	if failure != nil || data.GetRows()[0].GetValues()[0].GetIntValue() != 0 {
		t.Fatalf("after the refused writes: %v %v", failure, data.GetRows())
	}
	mustExecute(t, c, "INSERT INTO "+table+" VALUES (2)")
}

func TestIntegrationSQLServerTile(t *testing.T) {
	c := connectTo(t, mssql.New(), engine.Config{EngineID: mssql.ID, Params: map[string]string{
		mssql.ParamHost: env("MSSQL_HOST", "127.0.0.1"), mssql.ParamPort: env("MSSQL_PORT", "1433"),
		mssql.ParamUser: env("MSSQL_USER", "sa"), mssql.ParamDatabase: env("MSSQL_DB", "queravue"),
		mssql.ParamEncrypt: "required", mssql.ParamTrust: "true",
	}}, env("MSSQL_SA_PASSWORD", "Queravue_dev1"))
	tg := Target{Conn: c, Lexer: sqlsplit.MSSQL, DialectID: "mssql"}
	if data, failure := RunSQL(context.Background(), tg, "SELECT TOP 3 name FROM sys.objects", generous()); failure != nil || len(data.GetRows()) != 3 {
		t.Fatalf("non-production: %v", failure)
	}
	tg.Production = true
	if _, failure := RunSQL(context.Background(), tg, "SELECT 1 AS n", generous()); failure.GetKind() != queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_READ_ONLY_UNAVAILABLE {
		t.Fatalf("production as sa: %v", failure)
	}
}

func TestIntegrationMongoSQLModeTile(t *testing.T) {
	c := connectTo(t, mongo.New(mongo.VariantMongoDB), engine.Config{EngineID: mongo.ID, Params: map[string]string{
		mongo.ParamHosts: env("MONGO_HOST", "127.0.0.1") + ":" + env("MONGO_PORT", "27017"), mongo.ParamReplicaSet: "rs0", mongo.ParamDirect: "false",
	}}, "")
	backend, _ := engine.As[engine.ShellBackend](c)
	data, failure := RunMongoSQL(context.Background(), backend, "queravue", "SELECT name, age FROM users WHERE active = true ORDER BY name", generous())
	if failure != nil || len(data.GetRows()) != 4 || len(data.GetColumns()) != 2 || data.GetRows()[0].GetValues()[0].GetTextValue() != "Ada Lovelace" {
		t.Fatalf("find: %v %v", failure, data.GetRows())
	}
	data, failure = RunMongoSQL(context.Background(), backend, "queravue", "SELECT active, COUNT(*) AS n FROM users GROUP BY active ORDER BY active", generous())
	if failure != nil || len(data.GetRows()) != 2 {
		t.Fatalf("aggregate: %v %v", failure, data.GetRows())
	}
}

type discardSink struct{}

func (discardSink) Columns([]engine.Column) error { return nil }
func (discardSink) Batch([][]engine.Value) error  { return nil }

const benchTileSQL = "SELECT g AS id, g * 2 AS amount, md5(g::text) AS label FROM generate_series(1, 5000) g"

func benchPostgres(b *testing.B) engine.Conn {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	c, err := postgres.New(postgres.VariantPostgres).Connect(ctx, engine.Config{EngineID: postgres.IDPostgres, Params: map[string]string{
		postgres.ParamHost: env("PG_HOST", "127.0.0.1"), postgres.ParamPort: env("PG_PORT", "5432"),
		postgres.ParamUser: env("PG_USER", "queravue"), postgres.ParamDatabase: env("PG_DB", "queravue"), postgres.ParamSSLMode: "disable",
	}}, engine.NewSecret(env("PG_PASSWORD", "queravue")))
	if err != nil {
		b.Fatalf("connect: %v", err)
	}
	b.Cleanup(func() { _ = c.Close() })
	return c
}

// The budget (ADR 0038, plan "Budgets") is RunSQL minus the bare statement:
// under 10 ms and 2 MiB for 5,000 rows. B/op bounds the peak heap from above.
func BenchmarkIntegrationTileOverhead(b *testing.B) {
	c := benchPostgres(b)
	ex, _ := engine.As[engine.Executor](c)
	b.Run("statement", func(b *testing.B) {
		b.ReportAllocs()
		for b.Loop() {
			if _, err := ex.Execute(context.Background(), engine.Statement{SQL: benchTileSQL}, discardSink{}); err != nil {
				b.Fatal(err)
			}
		}
	})
	b.Run("RunSQL", func(b *testing.B) {
		tg := Target{Conn: c, Lexer: sqlsplit.Postgres, DialectID: "postgres"}
		b.ReportAllocs()
		for b.Loop() {
			data, failure := RunSQL(context.Background(), tg, benchTileSQL, Bounds{Rows: 5000, Bytes: 2 << 20, Timeout: 30 * time.Second})
			if failure != nil || len(data.GetRows()) != 5000 || data.GetTruncated() {
				b.Fatalf("%v rows=%d truncated=%v", failure, len(data.GetRows()), data.GetTruncated())
			}
			b.ReportMetric(float64(proto.Size(data)), "reply-bytes")
		}
	})
	b.Run("RunSQL+marshal", func(b *testing.B) {
		tg := Target{Conn: c, Lexer: sqlsplit.Postgres, DialectID: "postgres"}
		var before, after runtime.MemStats
		runtime.GC()
		runtime.ReadMemStats(&before)
		var held *queravuev1.ChartData
		b.ReportAllocs()
		for b.Loop() {
			data, failure := RunSQL(context.Background(), tg, benchTileSQL, Bounds{Rows: 5000, Bytes: 2 << 20, Timeout: 30 * time.Second})
			if failure != nil {
				b.Fatal(failure)
			}
			if _, err := proto.Marshal(data); err != nil {
				b.Fatal(err)
			}
			held = data
		}
		runtime.GC()
		runtime.ReadMemStats(&after)
		b.ReportMetric(float64(after.HeapAlloc)-float64(before.HeapAlloc), "retained-B")
		runtime.KeepAlive(held)
	})
}
