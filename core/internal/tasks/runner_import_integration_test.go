//go:build integration

package tasks_test

import (
	"bufio"
	"context"
	"encoding/json"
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
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/transfer"
)

const perfImportBytes = 1 << 30

type firstCellCounter struct{ value int64 }

func (*firstCellCounter) Columns([]engine.Column) error { return nil }

func (c *firstCellCounter) Batch(rows [][]engine.Value) error {
	c.value = rows[0][0].Int
	return nil
}

func countRows(t *testing.T, ex engine.Executor, table string) int64 {
	t.Helper()
	sink := &firstCellCounter{}
	if _, err := ex.Execute(context.Background(), engine.Statement{SQL: "SELECT count(*) FROM " + table}, sink); err != nil {
		t.Fatal(err)
	}
	return sink.value
}

func postgresImportJob(f *exportFixture, spec *queravuev1.ImportSpec) tasks.Job {
	return tasks.Job{ID: "job-1", Name: "Load", Kind: tasks.KindImport, ConnectionID: f.connID, Spec: spec, Policy: tasks.Policy{MaxAttempts: 1}}
}

func importSpecFor(path string, table *queravuev1.TableRef) *queravuev1.ImportSpec {
	return &queravuev1.ImportSpec{
		InputRootId: tasks.DefaultOutputRootID, Path: path, Format: queravuev1.TransferFormat_TRANSFER_FORMAT_CSV,
		FormatOptions: &queravuev1.TransferFormatOptions{Header: true},
		Target:        &queravuev1.ImportTarget{Target: &queravuev1.ImportTarget_ExistingTable{ExistingTable: table}},
	}
}

func writeRootFile(t *testing.T, f *exportFixture, name, content string) {
	t.Helper()
	if err := os.MkdirAll(f.rootDir, 0o750); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(f.rootDir, name), []byte(content), 0o600); err != nil {
		t.Fatal(err)
	}
}

func TestIntegrationImportPostgresExistingAndNewTable(t *testing.T) {
	f, ex := postgresFixture(t)
	runner := tasks.NewImportRunner(tasks.RunnerDeps{Connections: f.connSvc, Roots: f.roots})
	execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_import")
	execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_import_new")
	execSQL(t, ex, "CREATE TABLE qv_task_import (id bigint PRIMARY KEY, name text, amount numeric(12,2))")
	t.Cleanup(func() {
		execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_import")
		execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_import_new")
	})
	var csv strings.Builder
	csv.WriteString("id,name,amount\n")
	for i := 1; i <= 1200; i++ {
		fmt.Fprintf(&csv, "%d,n%d,%d.50\n", i, i, i)
	}
	writeRootFile(t, f, "rows.csv", csv.String())
	ref := &queravuev1.TableRef{Schema: "public", Table: "qv_task_import"}

	t.Run("existing table", func(t *testing.T) {
		env, _ := f.env(nil)
		res, err := runner.Run(context.Background(), postgresImportJob(f, importSpecFor("rows.csv", ref)), env)
		if err != nil || res.Summary.Rows != 1200 {
			t.Fatalf("res = %+v, err = %v", res, err)
		}
		if got := countRows(t, ex, "qv_task_import"); got != 1200 {
			t.Fatalf("table has %d rows", got)
		}
	})

	t.Run("duplicate key stops and reports what committed", func(t *testing.T) {
		env, _ := f.env(nil)
		res, err := runner.Run(context.Background(), postgresImportJob(f, importSpecFor("rows.csv", ref)), env)
		if kindOf(err) != tasks.ErrorConstraint {
			t.Fatalf("err = %v, want constraint", err)
		}
		if res.Summary.Rows != 0 || countRows(t, ex, "qv_task_import") != 1200 {
			t.Errorf("committed %d, table %d", res.Summary.Rows, countRows(t, ex, "qv_task_import"))
		}
	})

	t.Run("skip policy skips the rejected rows", func(t *testing.T) {
		execSQL(t, ex, "DELETE FROM qv_task_import WHERE id > 1000")
		spec := importSpecFor("rows.csv", ref)
		spec.ErrorPolicy = queravuev1.ImportErrorPolicy_IMPORT_ERROR_POLICY_SKIP
		spec.MaxRowErrors = 5000
		env, _ := f.env(nil)
		res, err := runner.Run(context.Background(), postgresImportJob(f, spec), env)
		if err != nil || res.Summary.Rows != 200 || res.Summary.RowsSkipped != 1000 {
			t.Fatalf("res = %+v, err = %v", res, err)
		}
	})

	t.Run("new table is created from the reviewed design", func(t *testing.T) {
		spec := importSpecFor("rows.csv", nil)
		spec.Target = &queravuev1.ImportTarget{Target: &queravuev1.ImportTarget_NewTable{NewTable: &queravuev1.NewTable{
			Table: &queravuev1.TableRef{Schema: "public", Table: "qv_task_import_new"},
			Columns: []*queravuev1.ColumnDetails{
				{Name: "id", TypeName: "bigint", Kind: queravuev1.ValueKind_VALUE_KIND_INT, IsPrimaryKey: true, PrimaryKeyOrder: 1},
				{Name: "name", TypeName: "text", Kind: queravuev1.ValueKind_VALUE_KIND_TEXT, Nullable: true},
				{Name: "amount", TypeName: "numeric(12,2)", Kind: queravuev1.ValueKind_VALUE_KIND_DECIMAL, Nullable: true},
			},
		}}}
		env, _ := f.env(nil)
		res, err := runner.Run(context.Background(), postgresImportJob(f, spec), env)
		if err != nil || res.Summary.Rows != 1200 {
			t.Fatalf("res = %+v, err = %v", res, err)
		}
		if got := countRows(t, ex, "qv_task_import_new"); got != 1200 {
			t.Fatalf("new table has %d rows", got)
		}
	})
}

func TestIntegrationImportPostgresCancelKeepsTheCommittedCount(t *testing.T) {
	f, ex := postgresFixture(t)
	runner := tasks.NewImportRunner(tasks.RunnerDeps{Connections: f.connSvc, Roots: f.roots})
	execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_import_cancel")
	execSQL(t, ex, "CREATE TABLE qv_task_import_cancel (id bigint, name text)")
	t.Cleanup(func() { execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_import_cancel") })
	var csv strings.Builder
	csv.WriteString("id,name\n")
	for i := 1; i <= 1_500_000; i++ {
		fmt.Fprintf(&csv, "%d,customer %d\n", i, i)
	}
	writeRootFile(t, f, "big.csv", csv.String())
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	env, log := f.env(nil)
	log.onLine = func(line string) {
		if strings.HasPrefix(line, "imported ") && !strings.HasPrefix(line, "imported 0 ") {
			cancel()
		}
	}
	spec := importSpecFor("big.csv", &queravuev1.TableRef{Schema: "public", Table: "qv_task_import_cancel"})
	res, err := runner.Run(ctx, postgresImportJob(f, spec), env)
	if kindOf(err) != tasks.ErrorCanceled {
		t.Fatalf("err = %v, want canceled", err)
	}
	table := countRows(t, ex, "qv_task_import_cancel")
	if res.Summary.Rows == 0 || res.Summary.Rows >= 1_500_000 || int64(res.Summary.Rows) != table {
		t.Fatalf("reported %d committed, table has %d", res.Summary.Rows, table)
	}
}

func TestIntegrationImportMongoCollection(t *testing.T) {
	reg, err := engine.NewRegistry(mongo.New(mongo.VariantMongoDB))
	if err != nil {
		t.Fatal(err)
	}
	params := map[string]string{mongo.ParamHosts: "127.0.0.1:27017", mongo.ParamReplicaSet: "rs0", mongo.ParamDirect: "false"}
	f := fixtureFor(t, t.TempDir(), reg, connections.Connection{Name: "mongo", EngineID: mongo.ID, Params: params}, nil)
	runner := tasks.NewImportRunner(tasks.RunnerDeps{Connections: f.connSvc, Roots: f.roots})
	conn, err := mongo.New(mongo.VariantMongoDB).Connect(context.Background(), engine.Config{EngineID: mongo.ID, Params: params}, engine.Secret{})
	if err != nil {
		t.Fatalf("connect mongo: %v (docker compose -f dev/docker-compose.yml up -d --wait mongo)", err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	ds, _ := engine.As[engine.DocumentStore](conn)
	t.Cleanup(func() { deleteAllDocuments(ds, "queravue", "qv_task_import") })
	collection := &queravuev1.CollectionRef{Database: "queravue", Collection: "qv_task_import"}
	spec := func(path string, format queravuev1.TransferFormat) *queravuev1.ImportSpec {
		return &queravuev1.ImportSpec{
			InputRootId: tasks.DefaultOutputRootID, Path: path, Format: format,
			FormatOptions: &queravuev1.TransferFormatOptions{Header: true},
			Target:        &queravuev1.ImportTarget{Target: &queravuev1.ImportTarget_Collection{Collection: collection}},
		}
	}
	var docs, csv strings.Builder
	csv.WriteString("name,city\n")
	for i := 1; i <= 400; i++ {
		fmt.Fprintf(&docs, `{"name":"n%d","n":{"$numberInt":"%d"}}`+"\n", i, i)
		fmt.Fprintf(&csv, "n%d,c%d\n", i, i)
	}
	writeRootFile(t, f, "docs.ndjson", docs.String())
	writeRootFile(t, f, "docs.csv", csv.String())

	for name, s := range map[string]*queravuev1.ImportSpec{
		"ndjson": spec("docs.ndjson", queravuev1.TransferFormat_TRANSFER_FORMAT_NDJSON),
		"csv":    spec("docs.csv", queravuev1.TransferFormat_TRANSFER_FORMAT_CSV),
	} {
		t.Run(name, func(t *testing.T) {
			deleteAllDocuments(ds, "queravue", "qv_task_import")
			env, _ := f.env(nil)
			res, err := runner.Run(context.Background(), postgresImportJob(f, s), env)
			if err != nil || res.Summary.Rows != 400 {
				t.Fatalf("res = %+v, err = %v", res, err)
			}
			count, err := ds.Count(context.Background(), "queravue", "qv_task_import", `{"name":{"$exists":true}}`, 0)
			if err != nil || count.N != 400 {
				t.Fatalf("collection holds %+v, err = %v", count, err)
			}
		})
	}
}

type idCollector struct{ ids []engine.Document }

func (c *idCollector) Batch(docs []engine.Document) error {
	for _, d := range docs {
		var parsed struct {
			ID json.RawMessage `json:"_id"`
		}
		if err := json.Unmarshal([]byte(d), &parsed); err != nil {
			return err
		}
		c.ids = append(c.ids, engine.Document(parsed.ID))
	}
	return nil
}

func deleteAllDocuments(ds engine.DocumentStore, database, collection string) {
	collected := &idCollector{}
	opt := engine.FindOptions{Database: database, Collection: collection, Projection: `{"_id":1}`}
	if err := ds.Find(context.Background(), opt, collected); err != nil || len(collected.ids) == 0 {
		return
	}
	_, _ = ds.Delete(context.Background(), database, collection, collected.ids, engine.WriteOptions{})
}

func writeGeneratedCSV(t *testing.T, path string, bytes int) {
	t.Helper()
	file, err := os.Create(path) //nolint:gosec // a test path
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = file.Close() }()
	w := bufio.NewWriterSize(file, 1<<20)
	_, _ = w.WriteString("id,name,amount,created,active,payload\n")
	written := 0
	for i := 1; written < bytes; i++ {
		n, _ := fmt.Fprintf(w, "%d,customer %d,%d.%02d,2024-02-29T12:00:00Z,%t,a payload of about forty characters\n", i, i, i%100000, i%100, i%2 == 0)
		written += n
	}
	if err := w.Flush(); err != nil {
		t.Fatal(err)
	}
}

// LOAD_PERF=1 go test -tags=integration -run TestIntegrationPerfImport1GiBThroughRunner -v -timeout 30m ./internal/tasks/
func TestIntegrationPerfImport1GiBThroughRunner(t *testing.T) {
	enginetest.SkipUnlessLoadPerf(t)
	f, ex := postgresFixture(t)
	runner := tasks.NewImportRunner(tasks.RunnerDeps{Connections: f.connSvc, Roots: f.roots, Parquet: transfer.ParquetConfig{Dir: t.TempDir()}})
	execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_perf_import")
	execSQL(t, ex, "CREATE TABLE qv_task_perf_import (id bigint, name text, amount numeric(14,2), created timestamptz, active boolean, payload text)")
	t.Cleanup(func() { execSQL(t, ex, "DROP TABLE IF EXISTS qv_task_perf_import") })
	if err := os.MkdirAll(f.rootDir, 0o750); err != nil {
		t.Fatal(err)
	}
	writeGeneratedCSV(t, filepath.Join(f.rootDir, "big.csv"), perfImportBytes)

	env, _ := f.env(nil)
	sampler := enginetest.StartRSSSampler(t)
	start := time.Now()
	res, err := runner.Run(context.Background(), postgresImportJob(f, importSpecFor("big.csv", &queravuev1.TableRef{Schema: "public", Table: "qv_task_perf_import"})), env)
	elapsed := time.Since(start)
	baseline, peak := sampler.Stop()
	if err != nil {
		t.Fatalf("Run: %v", err)
	}
	t.Logf("import 1 GiB CSV into postgres through the runner: %d rows in %.1fs (%.0f rows/s, %.1f MiB/s), RSS baseline %.1f MiB, peak %.1f MiB (+%.1f)",
		res.Summary.Rows, elapsed.Seconds(), float64(res.Summary.Rows)/elapsed.Seconds(), 1024/elapsed.Seconds(), baseline, peak, peak-baseline)
	if counted := countRows(t, ex, "qv_task_perf_import"); uint64(counted) != res.Summary.Rows {
		t.Errorf("table holds %d rows, the run reported %d", counted, res.Summary.Rows)
	}
	if peak-baseline > float64(enginetest.LoadRSSBudgetMiB) {
		t.Errorf("RSS peak grew %.1f MiB, budget %d MiB", peak-baseline, enginetest.LoadRSSBudgetMiB)
	}
}
