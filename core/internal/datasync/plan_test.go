package datasync

import (
	"context"
	"database/sql"
	"errors"
	"path/filepath"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

func openSQLitePair(t *testing.T, srcStmts, dstStmts []string, specs []*pb.TablePair) (*datadiff.Store, []datacompare.Pair) {
	t.Helper()
	dir := t.TempDir()
	srcPath := filepath.Join(dir, "src.db")
	dstPath := filepath.Join(dir, "dst.db")
	execFile := func(path string, stmts []string) engine.Conn {
		db, err := sql.Open("sqlite", path)
		if err != nil {
			t.Fatal(err)
		}
		for _, s := range stmts {
			if _, err := db.Exec(s); err != nil {
				t.Fatalf("exec %q: %v", s, err)
			}
		}
		_ = db.Close()
		c, err := sqlite.New().Connect(context.Background(), engine.Config{EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: path}}, engine.Secret{})
		if err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _ = c.Close() })
		return c
	}
	srcConn := execFile(srcPath, srcStmts)
	dstConn := execFile(dstPath, dstStmts)
	begin := func(ctx context.Context) (context.Context, func(), error) { return ctx, func() {}, nil }

	store, err := datadiff.CreateStore(context.Background(), t.TempDir(), 0)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })

	pairs := make([]datacompare.Pair, len(specs))
	for i, spec := range specs {
		srcEp := datacompare.Endpoint{EngineID: sqlite.ID, Conn: srcConn, Dialect: sqldialect.SQLite, Table: spec.GetSource(), Begin: begin}
		dstEp := datacompare.Endpoint{EngineID: sqlite.ID, Conn: dstConn, Dialect: sqldialect.SQLite, Table: spec.GetTarget(), Begin: begin}
		p, err := datacompare.NewPair(context.Background(), spec, srcEp, dstEp)
		if err != nil {
			t.Fatal(err)
		}
		pairs[i] = p
		if _, err := datacompare.Run(context.Background(), store, uint32(i), p, func(uint64, uint64) error { return nil }); err != nil {
			t.Fatal(err)
		}
	}
	return store, pairs
}

func TestPlanFKOrderingAndCycle(t *testing.T) {
	srcSQL := []string{
		`CREATE TABLE parents (id INTEGER PRIMARY KEY, name TEXT)`,
		`CREATE TABLE children (id INTEGER PRIMARY KEY, parent_id INTEGER REFERENCES parents(id))`,
		`INSERT INTO parents VALUES (1, 'p1')`,
		`INSERT INTO children VALUES (10, 1)`,
	}
	dstSQL := []string{
		`CREATE TABLE parents (id INTEGER PRIMARY KEY, name TEXT)`,
		`CREATE TABLE children (id INTEGER PRIMARY KEY, parent_id INTEGER REFERENCES parents(id))`,
	}
	specs := []*pb.TablePair{
		{Source: &pb.TableRef{Table: "children"}, Target: &pb.TableRef{Table: "children"}},
		{Source: &pb.TableRef{Table: "parents"}, Target: &pb.TableRef{Table: "parents"}},
	}
	store, pairs := openSQLitePair(t, srcSQL, dstSQL, specs)
	sels := []*pb.SyncSelection{
		{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}},
		{Pair: 1, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}},
	}
	plan, err := BuildPlan(context.Background(), store, pairs, sels, SourceToTarget, false)
	if err != nil {
		t.Fatal(err)
	}
	if len(plan.InsertOrder) != 2 || plan.Tables[plan.InsertOrder[0]].Meta.DML.Table != "parents" {
		t.Fatalf("expected parents first in InsertOrder, got %v", plan.InsertOrder)
	}
	if plan.Tables[plan.DeleteOrder[0]].Meta.DML.Table != "children" {
		t.Fatalf("expected children first in DeleteOrder, got %v", plan.DeleteOrder)
	}
	if plan.HasCycle {
		t.Fatal("expected no cycle")
	}

	cycleSQL := []string{
		`CREATE TABLE nodes (id INTEGER PRIMARY KEY, parent_id INTEGER REFERENCES nodes(id))`,
		`INSERT INTO nodes VALUES (1, 2), (2, 1)`,
	}
	cycleDst := []string{`CREATE TABLE nodes (id INTEGER PRIMARY KEY, parent_id INTEGER REFERENCES nodes(id))`}
	cStore, cPairs := openSQLitePair(t, cycleSQL, cycleDst, []*pb.TablePair{{Source: &pb.TableRef{Table: "nodes"}, Target: &pb.TableRef{Table: "nodes"}}})
	cPlan, err := BuildPlan(context.Background(), cStore, cPairs, []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}}}, SourceToTarget, false)
	if err != nil {
		t.Fatal(err)
	}
	if !cPlan.HasCycle || !cPlan.DeferConstraints || len(cPlan.Warnings) == 0 {
		t.Fatalf("expected cycle with deferred constraints and warning, got %+v", cPlan)
	}
}

func TestPlanGeneratedColumnsAndTargetOnlyNotNull(t *testing.T) {
	srcSQL := []string{
		`CREATE TABLE items (id INTEGER PRIMARY KEY, price INTEGER, doubled INTEGER GENERATED ALWAYS AS (price * 2) STORED)`,
		`INSERT INTO items (id, price) VALUES (1, 10)`,
	}
	dstSQL := []string{
		`CREATE TABLE items (id INTEGER PRIMARY KEY, price INTEGER, doubled INTEGER GENERATED ALWAYS AS (price * 2) STORED)`,
	}
	store, pairs := openSQLitePair(t, srcSQL, dstSQL, []*pb.TablePair{{Source: &pb.TableRef{Table: "items"}, Target: &pb.TableRef{Table: "items"}}})
	plan, err := BuildPlan(context.Background(), store, pairs, []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}}}, SourceToTarget, false)
	if err != nil {
		t.Fatal(err)
	}
	if !plan.Tables[0].Meta.GeneratedCols["doubled"] {
		t.Fatalf("expected doubled to be detected as generated: %+v", plan.Tables[0].Meta)
	}
	if len(plan.Warnings) == 0 || !strings.Contains(plan.Warnings[0], "doubled") {
		t.Fatalf("expected generated column warning, got %v", plan.Warnings)
	}

	// Target-only NOT NULL column without default must fail before any statement runs.
	src2 := []string{
		`CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT)`,
		`INSERT INTO items VALUES (1, 'a')`,
	}
	dst2 := []string{
		`CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT, required_tag TEXT NOT NULL)`,
	}
	spec2 := &pb.TablePair{
		Source:               &pb.TableRef{Table: "items"},
		Target:               &pb.TableRef{Table: "items"},
		IgnoredTargetColumns: []string{"required_tag"},
	}
	store2, pairs2 := openSQLitePair(t, src2, dst2, []*pb.TablePair{spec2})
	_, err = BuildPlan(context.Background(), store2, pairs2, []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}}}, SourceToTarget, false)
	if !errors.Is(err, ErrInvalid) || !strings.Contains(err.Error(), "required_tag") {
		t.Fatalf("expected ErrInvalid naming required_tag, got %v", err)
	}
}

func TestPlanTargetToSourceDirection(t *testing.T) {
	srcSQL := []string{`CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT)`, `INSERT INTO items VALUES (1, 's1')`}
	dstSQL := []string{`CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT)`, `INSERT INTO items VALUES (1, 't1'), (2, 't2')`}
	store, pairs := openSQLitePair(t, srcSQL, dstSQL, []*pb.TablePair{{Source: &pb.TableRef{Table: "items"}, Target: &pb.TableRef{Table: "items"}}})
	plan, err := BuildPlan(context.Background(), store, pairs, []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_UNSPECIFIED}}}, TargetToSource, false)
	if err != nil {
		t.Fatal(err)
	}
	if plan.TotalInserts != 1 || plan.TotalUpdates != 1 || plan.TotalDeletes != 0 {
		t.Fatalf("expected 1 insert (from target-only row 2), 1 update, 0 deletes; got ins=%d upd=%d del=%d", plan.TotalInserts, plan.TotalUpdates, plan.TotalDeletes)
	}
}

type fakeSQLPair struct {
	datacompare.SQLSyncAccess
	dialect sqldialect.Dialect
}

func (f fakeSQLPair) SideEndpoint(datadiff.Side) datacompare.Endpoint {
	return datacompare.Endpoint{Dialect: f.dialect}
}

func TestValidateTargetsClickHouseAndOracleIdentity(t *testing.T) {
	chPlan := &Plan{
		Direction: SourceToTarget,
		Tables:    []*TablePlan{{Pair: fakeSQLPair{dialect: sqldialect.ClickHouse}, InsertCount: 1}},
	}
	if err := validateTargets(chPlan); !errors.Is(err, ErrUnsupported) {
		t.Fatalf("expected ErrUnsupported for ClickHouse, got %v", err)
	}

	oraPlan := &Plan{
		Direction: SourceToTarget,
		Tables: []*TablePlan{{
			Pair:        fakeSQLPair{dialect: sqldialect.Oracle},
			InsertCount: 1,
			Meta: TableMeta{
				DML: sqldialect.DMLTable{Schema: "HR", Table: "USERS", Identity: sqldialect.IdentityAlways, IdentityCol: "ID"},
			},
		}},
	}
	err := validateTargets(oraPlan)
	if !errors.Is(err, ErrUnsupported) {
		t.Fatalf("expected ErrUnsupported for Oracle GENERATED ALWAYS, got %v", err)
	}
	var se *Error
	if !errors.As(err, &se) || !strings.Contains(se.Hint, "GENERATED BY DEFAULT AS IDENTITY") {
		t.Fatalf("expected ALTER TABLE hint, got %v", err)
	}
}

func TestScriptBeginCommitAndSizeCap(t *testing.T) {
	cycleSQL := []string{
		`CREATE TABLE nodes (id INTEGER PRIMARY KEY, parent_id INTEGER REFERENCES nodes(id))`,
		`INSERT INTO nodes VALUES (1, 2), (2, 1)`,
	}
	cycleDst := []string{`CREATE TABLE nodes (id INTEGER PRIMARY KEY, parent_id INTEGER REFERENCES nodes(id))`}
	store, pairs := openSQLitePair(t, cycleSQL, cycleDst, []*pb.TablePair{{Source: &pb.TableRef{Table: "nodes"}, Target: &pb.TableRef{Table: "nodes"}}})
	sels := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}}}

	res, err := BuildScript(context.Background(), store, pairs, sels, SourceToTarget, false)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(res.Script, "BEGIN;\nPRAGMA defer_foreign_keys = ON;") || !strings.HasSuffix(res.Script, "COMMIT;\n") {
		t.Fatalf("expected script wrapped in BEGIN/COMMIT with defer pragma, got:\n%s", res.Script)
	}

	prev := maxScriptBytes
	maxScriptBytes = 40
	t.Cleanup(func() { maxScriptBytes = prev })
	_, err = BuildScript(context.Background(), store, pairs, sels, SourceToTarget, false)
	if !errors.Is(err, ErrInvalid) {
		t.Fatalf("expected ErrInvalid on size cap, got %v", err)
	}
}

func TestPlanNonDeferrableCycleAndSequenceWarning(t *testing.T) {
	plan := &Plan{
		Direction: SourceToTarget,
		Tables: []*TablePlan{
			{
				Pair:        fakeSQLPair{dialect: sqldialect.DuckDB},
				InsertCount: 1,
				Meta: TableMeta{
					Details: engine.TableDetails{
						ForeignKeys: []engine.ForeignKeyDef{{Name: "fk_self", ReferencedTable: "t"}},
					},
					DML:              sqldialect.DMLTable{Table: "t", Identity: sqldialect.IdentityByDefault, IdentityCol: "id"},
					NonDeferrableFKs: map[string]bool{"fk_self": true},
				},
			},
		},
		CycleTables: make(map[int]bool),
	}
	orderTablesByFK(plan)
	collectPlanWarnings(plan)
	if !plan.HasCycle || plan.DeferConstraints {
		t.Fatalf("expected non-deferrable cycle, got HasCycle=%v Defer=%v", plan.HasCycle, plan.DeferConstraints)
	}
	if len(plan.Warnings) < 2 || !strings.Contains(plan.Warnings[1], "sequence/identity") {
		t.Fatalf("expected cycle + sequence warnings, got %v", plan.Warnings)
	}
}
