//go:build integration

package tasks_test

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/enginetest"
	"github.com/doubledare704/queravue/core/internal/engine/mongo"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/transfer"
)

const perfExportRows = 1_000_000

var postgresParams = map[string]string{
	postgres.ParamHost: "127.0.0.1", postgres.ParamPort: "5432", postgres.ParamUser: "queravue",
	postgres.ParamDatabase: "queravue", postgres.ParamSSLMode: "disable",
}

func postgresFixture(t *testing.T) (*exportFixture, engine.Executor) {
	t.Helper()
	reg, err := engine.NewRegistry(postgres.New(postgres.VariantPostgres))
	if err != nil {
		t.Fatal(err)
	}
	password := "queravue"
	f := fixtureFor(t, t.TempDir(), reg, connections.Connection{Name: "pg", EngineID: postgres.IDPostgres, Params: postgresParams}, &password)
	conn, err := postgres.New(postgres.VariantPostgres).Connect(context.Background(),
		engine.Config{EngineID: postgres.IDPostgres, Params: postgresParams}, engine.NewSecret(password))
	if err != nil {
		t.Fatalf("connect postgres: %v (docker compose -f dev/docker-compose.yml up -d --wait postgres)", err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	ex, _ := engine.As[engine.Executor](conn)
	return f, ex
}

func execSQL(t *testing.T, ex engine.Executor, sql string) {
	t.Helper()
	if _, err := ex.Execute(context.Background(), engine.Statement{SQL: sql}, discardSink{}); err != nil {
		t.Fatalf("%s: %v", sql, err)
	}
}

func tableSpec(table string, format queravuev1.TransferFormat) *queravuev1.ExportSpec {
	return &queravuev1.ExportSpec{
		Source: &queravuev1.ExportSource{Source: &queravuev1.ExportSource_Table{Table: &queravuev1.ExportTableSource{
			Table: &queravuev1.TableRef{Schema: "public", Table: table},
		}}},
		Options:      &queravuev1.ExportOptions{Format: format, FormatOptions: &queravuev1.TransferFormatOptions{Header: true}},
		NameTemplate: "out.{ext}",
	}
}

func TestIntegrationExportPostgresTableEveryFormat(t *testing.T) {
	f, ex := postgresFixture(t)
	execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_export")
	execSQL(t, ex, "CREATE TABLE qv_task_export (id bigint PRIMARY KEY, name text, amount numeric(12,2))")
	execSQL(t, ex, "INSERT INTO qv_task_export SELECT g, 'n' || g, g / 4.0 FROM generate_series(1, 1200) g")
	t.Cleanup(func() { execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_export") })
	formats := map[string]queravuev1.TransferFormat{
		"csv": queravuev1.TransferFormat_TRANSFER_FORMAT_CSV, "ndjson": queravuev1.TransferFormat_TRANSFER_FORMAT_NDJSON,
		"sql": queravuev1.TransferFormat_TRANSFER_FORMAT_SQL,
	}
	for name, format := range formats {
		t.Run(name, func(t *testing.T) {
			env, _ := f.env(nil)
			res, err := f.runner.Run(context.Background(), f.job(tableSpec("qv_task_export", format)), env)
			if err != nil {
				t.Fatalf("Run: %v", err)
			}
			if res.Summary.Rows != 1200 {
				t.Fatalf("rows = %d, want 1200", res.Summary.Rows)
			}
			if _, err := os.Stat(filepath.Join(f.rootDir, res.Summary.OutputPath)); err != nil {
				t.Fatal(err)
			}
			noPartFiles(t, f.rootDir)
		})
	}
}

func TestIntegrationExportPostgresCancelKeepsSummaryAndLeavesNoPartFile(t *testing.T) {
	f, ex := postgresFixture(t)
	execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_cancel")
	execSQL(t, ex, "CREATE TABLE qv_task_cancel AS SELECT g AS id, repeat('x', 200) AS pad FROM generate_series(1, 3000000) g")
	t.Cleanup(func() { execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_cancel") })
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	env, log := f.env(nil)
	log.onLine = func(m string) {
		if strings.HasPrefix(m, "exported ") {
			cancel()
		}
	}
	res, err := f.runner.Run(ctx, f.job(tableSpec("qv_task_cancel", queravuev1.TransferFormat_TRANSFER_FORMAT_CSV)), env)
	if kindOf(err) != tasks.ErrorCanceled {
		t.Fatalf("err = %v, want canceled", err)
	}
	if res.Summary.Rows == 0 || res.Summary.OutputPath != "" {
		t.Errorf("summary = %+v, want partial rows and no output path", res.Summary)
	}
	noPartFiles(t, f.rootDir)
	if entries, _ := os.ReadDir(f.rootDir); len(entries) != 0 {
		t.Errorf("canceled export left %d files", len(entries))
	}
}

func TestIntegrationExportMongoCollection(t *testing.T) {
	reg, err := engine.NewRegistry(mongo.New(mongo.VariantMongoDB))
	if err != nil {
		t.Fatal(err)
	}
	params := map[string]string{mongo.ParamHosts: "127.0.0.1:27017", mongo.ParamReplicaSet: "rs0", mongo.ParamDirect: "false"}
	f := fixtureFor(t, t.TempDir(), reg, connections.Connection{Name: "mongo", EngineID: mongo.ID, Params: params}, nil)
	conn, err := mongo.New(mongo.VariantMongoDB).Connect(context.Background(), engine.Config{EngineID: mongo.ID, Params: params}, engine.Secret{})
	if err != nil {
		t.Fatalf("connect mongo: %v (docker compose -f dev/docker-compose.yml up -d --wait mongo)", err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	ds, _ := engine.As[engine.DocumentStore](conn)
	docs := make([]engine.Document, 300)
	for i := range docs {
		docs[i] = fmt.Sprintf(`{"_id":{"$numberInt":"%d"},"name":"n%d","nested":{"k":{"$numberInt":"%d"}}}`, i+1, i, i)
	}
	ids, err := ds.Insert(context.Background(), "queravue", "qv_task_export", docs, engine.WriteOptions{})
	if err != nil {
		t.Fatalf("insert: %v", err)
	}
	t.Cleanup(func() {
		_, _ = ds.Delete(context.Background(), "queravue", "qv_task_export", ids, engine.WriteOptions{})
	})

	source := &queravuev1.ExportSource{Source: &queravuev1.ExportSource_Collection{Collection: &queravuev1.ExportCollectionSource{
		Collection: &queravuev1.CollectionRef{Database: "queravue", Collection: "qv_task_export"},
		FieldPaths: []string{"_id", "name", "nested.k"},
	}}}
	for name, format := range map[string]queravuev1.TransferFormat{
		"ndjson": queravuev1.TransferFormat_TRANSFER_FORMAT_NDJSON, "csv": queravuev1.TransferFormat_TRANSFER_FORMAT_CSV,
	} {
		t.Run(name, func(t *testing.T) {
			spec := &queravuev1.ExportSpec{Source: source, Options: &queravuev1.ExportOptions{Format: format}, NameTemplate: "docs.{ext}"}
			env, _ := f.env(nil)
			res, err := f.runner.Run(context.Background(), f.job(spec), env)
			if err != nil {
				t.Fatalf("Run: %v", err)
			}
			if res.Summary.Rows != 300 {
				t.Fatalf("rows = %d, want 300", res.Summary.Rows)
			}
			noPartFiles(t, f.rootDir)
		})
	}
}

// LOAD_PERF=1 go test -tags=integration,duckdb -run TestIntegrationPerfExportThroughRunner -v -timeout 30m ./internal/tasks/
func TestIntegrationPerfExportThroughRunner(t *testing.T) {
	enginetest.SkipUnlessLoadPerf(t)
	f, ex := postgresFixture(t)
	f.runner = tasks.NewExportRunner(tasks.RunnerDeps{
		Connections: f.connSvc, Roots: f.roots,
		Parquet: transfer.ParquetConfig{Dir: t.TempDir(), MemoryLimit: "24MiB"},
	})
	execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_perf")
	execSQL(t, ex, "CREATE TABLE qv_task_perf (id bigint, name text, amount numeric(14,2), created timestamptz, active boolean, payload text)")
	t.Cleanup(func() { execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_perf") })
	execSQL(t, ex, fmt.Sprintf(`INSERT INTO qv_task_perf SELECT g, 'customer ' || g, (g %% 100000) + (g %% 100) / 100.0, timestamptz '2024-02-29 12:00:00+00' + g * interval '1 second', g %% 2 = 0, 'a payload of about forty characters' FROM generate_series(1, %d) g`, perfExportRows))

	for _, c := range []struct {
		name   string
		format queravuev1.TransferFormat
		extra  float64
	}{
		{"csv", queravuev1.TransferFormat_TRANSFER_FORMAT_CSV, 0},
		{"ndjson", queravuev1.TransferFormat_TRANSFER_FORMAT_NDJSON, 0},
		{"sql", queravuev1.TransferFormat_TRANSFER_FORMAT_SQL, 0},
		{"parquet", queravuev1.TransferFormat_TRANSFER_FORMAT_PARQUET, 25},
	} {
		t.Run(c.name, func(t *testing.T) {
			if c.name == "parquet" && !transfer.ParquetAvailable {
				t.Skip("this build has no DuckDB (use -tags=integration,duckdb)")
			}
			env, _ := f.env(nil)
			sampler := enginetest.StartRSSSampler(t)
			start := time.Now()
			res, err := f.runner.Run(context.Background(), f.job(tableSpec("qv_task_perf", c.format)), env)
			elapsed := time.Since(start)
			baseline, peak := sampler.Stop()
			if err != nil {
				t.Fatalf("Run: %v", err)
			}
			t.Logf("export %d rows to %s through the runner: %.1fs (%.0f rows/s), %.1f MiB, RSS baseline %.1f MiB, peak %.1f MiB (+%.1f)",
				res.Summary.Rows, c.name, elapsed.Seconds(), float64(res.Summary.Rows)/elapsed.Seconds(), float64(res.Summary.Bytes)/(1<<20), baseline, peak, peak-baseline)
			if res.Summary.Rows != perfExportRows {
				t.Errorf("%d rows exported", res.Summary.Rows)
			}
			if budget := float64(enginetest.LoadRSSBudgetMiB) + c.extra; peak-baseline > budget {
				t.Errorf("RSS peak grew %.1f MiB, budget %.0f MiB", peak-baseline, budget)
			}
		})
	}
}
