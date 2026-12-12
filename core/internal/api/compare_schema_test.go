package api_test

import (
	"context"
	"database/sql"
	"path/filepath"
	"strings"
	"testing"

	"google.golang.org/grpc"

	"github.com/doubledare704/queravue/core/internal/api"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/schema"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/session"
)

type pathOpener map[string]string

func (o pathOpener) Open(ctx context.Context, id string) (engine.Conn, engine.Descriptor, error) {
	e := sqlite.New()
	c, err := e.Connect(ctx, engine.Config{EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: o[id]}}, engine.Secret{})
	return c, e.Descriptor(), err
}

type diffStream struct {
	grpc.ServerStream
	ctx    context.Context
	events []*pb.StartSchemaDiffResponse
}

func (s *diffStream) Context() context.Context { return s.ctx }
func (s *diffStream) Send(e *pb.StartSchemaDiffResponse) error {
	s.events = append(s.events, e)
	return nil
}

func seedSQLite(t *testing.T, path string, statements ...string) {
	t.Helper()
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = db.Close() }()
	for _, s := range statements {
		if _, err := db.Exec(s); err != nil {
			t.Fatal(err)
		}
	}
}

type compareEnv struct {
	svc        *api.CompareService
	history    *history.Store
	target     string
	targetFile string
	stateDir   string
	sessions   *session.Manager
}

func compareSetup(t *testing.T, productionTarget bool, sourceSQL, targetSQL []string) compareEnv {
	t.Helper()
	dir := t.TempDir()
	paths := pathOpener{"src": filepath.Join(dir, "src.db"), "tgt": filepath.Join(dir, "tgt.db")}
	seedSQLite(t, paths["src"], sourceSQL...)
	seedSQLite(t, paths["tgt"], targetSQL...)
	mgr := session.NewManager(paths)
	t.Cleanup(mgr.Shutdown)
	hist, err := history.NewStore(":memory:", 100, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = hist.Close() })
	reg, err := engine.NewRegistry(sqlite.New())
	if err != nil {
		t.Fatal(err)
	}
	store := connections.NewFileStore(dir)
	_ = store.Save([]connections.Connection{
		{ID: "src", Name: "S", EngineID: "sqlite"},
		{ID: "tgt", Name: "T", EngineID: "sqlite", Production: productionTarget},
	})
	svc := api.NewCompareService(mgr, connections.NewService(reg, store, secrets.NewMemory()), hist, schema.NewCache(), nil)
	return compareEnv{svc: svc, history: hist, target: "tgt", targetFile: paths["tgt"], stateDir: t.TempDir(), sessions: mgr}
}

func (e compareEnv) diff(t *testing.T) *pb.SchemaDiffSummary {
	t.Helper()
	stream := &diffStream{ctx: context.Background()}
	req := &pb.StartSchemaDiffRequest{Source: &pb.CompareSide{ConnectionId: "src"}, Target: &pb.CompareSide{ConnectionId: e.target}}
	if err := e.svc.StartSchemaDiff(req, stream); err != nil {
		t.Fatal(err)
	}
	last := stream.events[len(stream.events)-1]
	if last.GetError() != nil {
		t.Fatalf("diff failed: %v", last.GetError())
	}
	return last.GetSummary()
}

func (e compareEnv) changeIDs(t *testing.T, diffID string) []string {
	t.Helper()
	resp, err := e.svc.GetSchemaDiff(context.Background(), &pb.GetSchemaDiffRequest{DiffId: diffID})
	if err != nil || resp.GetError() != nil {
		t.Fatalf("GetSchemaDiff: %v %v", err, resp.GetError())
	}
	var ids []string
	for _, c := range resp.GetChanges() {
		ids = append(ids, c.GetId())
	}
	return ids
}

var (
	sourceSchema = []string{
		`CREATE TABLE customers (id INTEGER PRIMARY KEY, name TEXT NOT NULL)`,
		`CREATE TABLE orders (id INTEGER PRIMARY KEY, customer_id INTEGER, total NUMERIC)`,
		`CREATE INDEX orders_customer ON orders (customer_id)`,
	}
	targetSchema = []string{
		`CREATE TABLE customers (id INTEGER PRIMARY KEY)`,
		`CREATE TABLE legacy (id INTEGER PRIMARY KEY)`,
	}
)

func TestCompareSchemaApplyThenRediffIsEmpty(t *testing.T) {
	e := compareSetup(t, false, sourceSchema, targetSchema)
	ctx := context.Background()
	summary := e.diff(t)
	ids := e.changeIDs(t, summary.GetDiffId())
	if len(ids) == 0 || summary.GetChangeCount() != uint64(len(ids)) {
		t.Fatalf("changes = %v, summary %+v", ids, summary)
	}

	preview, err := e.svc.BuildMigration(ctx, &pb.BuildMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: ids})
	if err != nil || preview.GetError() != nil {
		t.Fatalf("BuildMigration: %v %v", err, preview.GetError())
	}
	if !preview.GetTransactional() || len(preview.GetStatements()) == 0 {
		t.Fatalf("preview = %+v", preview)
	}

	refused, _ := e.svc.ApplyMigration(ctx, &pb.ApplyMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: ids})
	if refused.GetError().GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED || refused.GetExecuted() != 0 {
		t.Fatalf("unconfirmed destructive apply: %+v", refused)
	}

	applied, err := e.svc.ApplyMigration(ctx, &pb.ApplyMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: ids, Confirmed: true})
	if err != nil || applied.GetError() != nil {
		t.Fatalf("ApplyMigration: %v %v", err, applied.GetError())
	}
	if applied.GetExecuted() != applied.GetTotal() || applied.GetTotal() != uint64(len(preview.GetStatements())) {
		t.Fatalf("applied = %+v, preview has %d statements", applied, len(preview.GetStatements()))
	}

	again := e.diff(t)
	if again.GetChangeCount() != 0 {
		t.Fatalf("re-diff found %v", e.changeIDs(t, again.GetDiffId()))
	}
	entries, _, _ := e.history.List(ctx, "", "", 50, 0)
	if len(entries) < len(preview.GetStatements()) {
		t.Errorf("history has %d entries", len(entries))
	}
}

func TestCompareSchemaSelectionPullsInDependencies(t *testing.T) {
	e := compareSetup(t, false, sourceSchema, targetSchema)
	summary := e.diff(t)
	var column string
	for _, id := range e.changeIDs(t, summary.GetDiffId()) {
		if strings.HasPrefix(id, "add_column:customers") {
			column = id
		}
	}
	if column == "" {
		t.Skip("no dependent change in this fixture")
	}
	resp, _ := e.svc.BuildMigration(context.Background(), &pb.BuildMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: []string{column}})
	if resp.GetError() != nil || len(resp.GetStatements()) != 1 {
		t.Fatalf("resp = %+v", resp)
	}
}

func TestCompareSchemaProductionNeedsConfirmationEvenForSafeChanges(t *testing.T) {
	e := compareSetup(t, true, sourceSchema, targetSchema)
	summary := e.diff(t)
	var create string
	for _, id := range e.changeIDs(t, summary.GetDiffId()) {
		if strings.HasPrefix(id, "create_table:") {
			create = id
		}
	}
	req := &pb.ApplyMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: []string{create}}
	refused, _ := e.svc.ApplyMigration(context.Background(), req)
	if refused.GetError().GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED || !strings.Contains(refused.GetError().GetMessage(), "production") {
		t.Fatalf("refused = %+v", refused)
	}
	req.Confirmed = true
	ok, _ := e.svc.ApplyMigration(context.Background(), req)
	if ok.GetError() != nil || ok.GetExecuted() == 0 || ok.GetExecuted() != ok.GetTotal() {
		t.Fatalf("confirmed = %+v", ok)
	}
}

func TestCompareSchemaRefusesStaleTargetAndReverseDirection(t *testing.T) {
	e := compareSetup(t, false, sourceSchema, targetSchema)
	summary := e.diff(t)
	ids := e.changeIDs(t, summary.GetDiffId())
	rev, _ := e.svc.BuildMigration(context.Background(), &pb.BuildMigrationRequest{
		DiffId: summary.GetDiffId(), SelectedChangeIds: ids, Direction: pb.MigrationDirection_MIGRATION_DIRECTION_TARGET_TO_SOURCE})
	if rev.GetError().GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID {
		t.Fatalf("reverse = %+v", rev)
	}
	e2 := compareSetup(t, false, sourceSchema, targetSchema)
	s2 := e2.diff(t)
	seedSQLite(t, e2.targetFile, `CREATE TABLE surprise (id INTEGER PRIMARY KEY)`)
	stale, _ := e2.svc.ApplyMigration(context.Background(), &pb.ApplyMigrationRequest{DiffId: s2.GetDiffId(), SelectedChangeIds: e2.changeIDs(t, s2.GetDiffId()), Confirmed: true})
	if stale.GetError().GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFLICT {
		t.Fatalf("stale = %+v", stale)
	}
}

func TestCompareSchemaCloseDiffReleasesIt(t *testing.T) {
	e := compareSetup(t, false, sourceSchema, targetSchema)
	summary := e.diff(t)
	if _, err := e.svc.CloseDiff(context.Background(), &pb.CloseDiffRequest{DiffId: summary.GetDiffId()}); err != nil {
		t.Fatal(err)
	}
	if _, err := e.svc.GetSchemaDiff(context.Background(), &pb.GetSchemaDiffRequest{DiffId: summary.GetDiffId()}); err == nil {
		t.Fatal("closed diff is still served")
	}
}

func TestCompareSchemaRefusesTargetWhoseViewDependenciesChanged(t *testing.T) {
	e := compareSetup(t, false, sourceSchema, targetSchema)
	summary := e.diff(t)
	seedSQLite(t, e.targetFile, `CREATE VIEW reports AS SELECT id FROM legacy`)
	stale, _ := e.svc.ApplyMigration(context.Background(), &pb.ApplyMigrationRequest{
		DiffId: summary.GetDiffId(), SelectedChangeIds: []string{"drop_table:legacy"}, Confirmed: true})
	if stale.GetError().GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFLICT {
		t.Fatalf("stale = %+v", stale)
	}
}

func TestCompareSchemaRefusesDatabaseTheConnectionIsNotOpenOn(t *testing.T) {
	e := compareSetup(t, false, sourceSchema, targetSchema)
	stream := &diffStream{ctx: context.Background()}
	req := &pb.StartSchemaDiffRequest{
		Source: &pb.CompareSide{ConnectionId: "src"}, Target: &pb.CompareSide{ConnectionId: "tgt", Database: "staging"},
	}
	if err := e.svc.StartSchemaDiff(req, stream); err != nil {
		t.Fatal(err)
	}
	last := stream.events[len(stream.events)-1]
	if last.GetError().GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID || !strings.Contains(last.GetError().GetMessage(), "staging") {
		t.Fatalf("last event = %+v", last)
	}
}

func TestCompareSchemaReportsPossibleRenameButMigratesDropAndAdd(t *testing.T) {
	e := compareSetup(t, false,
		[]string{`CREATE TABLE people (id INTEGER PRIMARY KEY, full_name TEXT)`},
		[]string{`CREATE TABLE people (id INTEGER PRIMARY KEY, name TEXT)`})
	summary := e.diff(t)
	resp, err := e.svc.GetSchemaDiff(context.Background(), &pb.GetSchemaDiffRequest{DiffId: summary.GetDiffId()})
	if err != nil || resp.GetError() != nil {
		t.Fatalf("GetSchemaDiff: %v %v", err, resp.GetError())
	}
	pairs := map[string]string{}
	for _, c := range resp.GetChanges() {
		pairs[c.GetId()] = c.GetPossibleRenameWith()
	}
	const drop, add = "drop_column:people.name", "add_column:people.full_name"
	if pairs[drop] != add || pairs[add] != drop {
		t.Fatalf("pairs = %v", pairs)
	}
	cases := []struct {
		name              string
		selected          []string
		wantDrop, wantAdd bool
	}{
		{"add only", []string{add}, false, true},
		{"drop only", []string{drop}, true, false},
		{"both", []string{drop, add}, true, true},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			build, _ := e.svc.BuildMigration(context.Background(), &pb.BuildMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: c.selected})
			if build.GetError() != nil {
				t.Fatalf("build: %v", build.GetError())
			}
			var sqlText []string
			for _, s := range build.GetStatements() {
				sqlText = append(sqlText, s.GetSql())
			}
			joined := strings.ToUpper(strings.Join(sqlText, "\n"))
			if strings.Contains(joined, "RENAME") || strings.Contains(joined, "DROP COLUMN") != c.wantDrop || strings.Contains(joined, "ADD COLUMN") != c.wantAdd {
				t.Errorf("statements = %v", sqlText)
			}
		})
	}
}
