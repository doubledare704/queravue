//go:build integration

package api_test

import (
	"context"
	"fmt"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/api"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/mssql"
	"github.com/doubledare704/queravue/core/internal/engine/mysql"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/schema"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/session"
)

type funcOpener func(ctx context.Context) (engine.Conn, engine.Descriptor, error)

func (f funcOpener) Open(ctx context.Context, _ string) (engine.Conn, engine.Descriptor, error) {
	return f(ctx)
}

type compareCell struct {
	name         string
	open         funcOpener
	engineID     string
	create, drop func(ns string) []string
	transactonal bool
}

func mysqlOpener(v mysql.Variant, id, port string) funcOpener {
	return func(ctx context.Context) (engine.Conn, engine.Descriptor, error) {
		e := mysql.New(v)
		conn, err := e.Connect(ctx, engine.Config{EngineID: id, Params: map[string]string{
			mysql.ParamHost: "127.0.0.1", mysql.ParamPort: port, mysql.ParamUser: "root",
		}}, engine.NewSecret("queravue"))
		return conn, e.Descriptor(), err
	}
}

func compareCells() []compareCell {
	mysqlNS := func(ns string) []string { return []string{"CREATE DATABASE `" + ns + "`"} }
	mysqlDrop := func(ns string) []string { return []string{"DROP DATABASE IF EXISTS `" + ns + "`"} }
	return []compareCell{
		{name: "mysql", open: mysqlOpener(mysql.VariantMySQL, mysql.IDMySQL, "3306"), engineID: mysql.IDMySQL, create: mysqlNS, drop: mysqlDrop},
		{name: "mariadb", open: mysqlOpener(mysql.VariantMariaDB, mysql.IDMariaDB, "3307"), engineID: mysql.IDMariaDB, create: mysqlNS, drop: mysqlDrop},
		{
			name: "postgres", engineID: postgres.IDPostgres, transactonal: true,
			open: func(ctx context.Context) (engine.Conn, engine.Descriptor, error) {
				e := postgres.New(postgres.VariantPostgres)
				conn, err := e.Connect(ctx, engine.Config{EngineID: postgres.IDPostgres, Params: map[string]string{
					postgres.ParamHost: "127.0.0.1", postgres.ParamPort: "5432", postgres.ParamUser: "queravue", postgres.ParamDatabase: "queravue",
				}}, engine.NewSecret("queravue"))
				return conn, e.Descriptor(), err
			},
			create: func(ns string) []string { return []string{`CREATE SCHEMA "` + ns + `"`} },
			drop:   func(ns string) []string { return []string{`DROP SCHEMA IF EXISTS "` + ns + `" CASCADE`} },
		},
		{
			name: "mssql", engineID: mssql.ID, transactonal: true,
			open: func(ctx context.Context) (engine.Conn, engine.Descriptor, error) {
				e := mssql.New()
				conn, err := e.Connect(ctx, engine.Config{EngineID: mssql.ID, Params: map[string]string{
					mssql.ParamHost: "127.0.0.1", mssql.ParamPort: "1433", mssql.ParamUser: "sa", mssql.ParamDatabase: "queravue",
					mssql.ParamEncrypt: "required", mssql.ParamTrust: "true",
				}}, engine.NewSecret("Queravue_dev1"))
				return conn, e.Descriptor(), err
			},
			create: func(ns string) []string { return []string{"CREATE SCHEMA [" + ns + "]"} },
			drop: func(ns string) []string {
				return []string{
					"DROP TABLE IF EXISTS [" + ns + "].[orders]", "DROP TABLE IF EXISTS [" + ns + "].[customers]",
					"DROP TABLE IF EXISTS [" + ns + "].[legacy]", "DROP SCHEMA IF EXISTS [" + ns + "]",
				}
			},
		},
	}
}

func (c compareCell) qualify(ns, table string) string {
	if c.engineID == mysql.IDMySQL || c.engineID == mysql.IDMariaDB {
		return "`" + ns + "`.`" + table + "`"
	}
	if c.engineID == mssql.ID {
		return "[" + ns + "].[" + table + "]"
	}
	return `"` + ns + `"."` + table + `"`
}

func (c compareCell) sourceTables(ns string) []string {
	cust, ord := c.qualify(ns, "customers"), c.qualify(ns, "orders")
	return []string{
		`CREATE TABLE ` + cust + ` (id integer NOT NULL PRIMARY KEY, name varchar(100) NOT NULL, email varchar(200))`,
		`CREATE TABLE ` + ord + ` (id integer NOT NULL PRIMARY KEY, customer_id integer NOT NULL, total decimal(10,2) DEFAULT 0, note varchar(50))`,
		`ALTER TABLE ` + ord + ` ADD CONSTRAINT orders_customer_fk FOREIGN KEY (customer_id) REFERENCES ` + cust + ` (id)`,
		`CREATE INDEX orders_customer_ix ON ` + ord + ` (customer_id)`,
		`ALTER TABLE ` + cust + ` ADD CONSTRAINT customers_email_uq UNIQUE (email)`,
	}
}

func (c compareCell) targetTables(ns string) []string {
	return []string{
		`CREATE TABLE ` + c.qualify(ns, "customers") + ` (id integer NOT NULL PRIMARY KEY, name varchar(50))`,
		`CREATE TABLE ` + c.qualify(ns, "legacy") + ` (id integer NOT NULL PRIMARY KEY)`,
	}
}

func execAll(t *testing.T, ex engine.Executor, statements []string) {
	t.Helper()
	for _, s := range statements {
		if _, err := ex.Execute(context.Background(), engine.Statement{SQL: s}, nilSink{}); err != nil {
			t.Fatalf("%s: %v", s, err)
		}
	}
}

func setupCompareCell(t *testing.T, c compareCell) (env compareEnv, src, tgt string, admin engine.Executor) {
	t.Helper()
	mgr := session.NewManager(c.open)
	t.Cleanup(mgr.Shutdown)
	sess, err := mgr.Open(context.Background(), "admin")
	if err != nil {
		t.Skipf("%s not reachable: %v", c.name, err)
	}
	ex, _ := engine.As[engine.Executor](sess.Conn)
	src, tgt = "qv_cmp_src_"+c.name, "qv_cmp_tgt_"+c.name
	for _, ns := range []string{src, tgt} {
		execAll(t, ex, c.drop(ns))
		execAll(t, ex, c.create(ns))
		t.Cleanup(func() { execAll(t, ex, c.drop(ns)) })
	}
	execAll(t, ex, c.sourceTables(src))
	execAll(t, ex, c.targetTables(tgt))
	hist, err := history.NewStore(":memory:", 100, nil)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = hist.Close() })
	reg, err := engine.NewRegistry(mysql.New(mysql.VariantMySQL))
	if err != nil {
		t.Fatal(err)
	}
	store := connections.NewFileStore(t.TempDir())
	_ = store.Save([]connections.Connection{{ID: "src", Name: "S", EngineID: c.engineID}, {ID: "tgt", Name: "T", EngineID: c.engineID}})
	svc := api.NewCompareService(mgr, connections.NewService(reg, store, secrets.NewMemory()), hist, schema.NewCache(), nil)
	return compareEnv{svc: svc, history: hist, target: "tgt"}, src, tgt, ex
}

func (e compareEnv) diffSides(t *testing.T, src, tgt string) *pb.SchemaDiffSummary {
	t.Helper()
	stream := &diffStream{ctx: context.Background()}
	req := &pb.StartSchemaDiffRequest{
		Source: &pb.CompareSide{ConnectionId: "src", Schema: src}, Target: &pb.CompareSide{ConnectionId: "tgt", Schema: tgt},
		Options: &pb.SchemaDiffOptions{Indexes: true, Constraints: true},
	}
	if err := e.svc.StartSchemaDiff(req, stream); err != nil {
		t.Fatal(err)
	}
	last := stream.events[len(stream.events)-1]
	if last.GetError() != nil {
		t.Fatalf("diff failed: %v", last.GetError())
	}
	return last.GetSummary()
}

func TestIntegration_CompareSchema_ApplyThenRediffIsEmpty(t *testing.T) {
	for _, c := range compareCells() {
		t.Run(c.name, func(t *testing.T) {
			env, src, tgt, _ := setupCompareCell(t, c)
			summary := env.diffSides(t, src, tgt)
			ids := env.changeIDs(t, summary.GetDiffId())
			var selectable []string
			for _, id := range ids {
				if !strings.HasPrefix(id, "alter_primary_key") {
					selectable = append(selectable, id)
				}
			}
			applied, err := env.svc.ApplyMigration(context.Background(), &pb.ApplyMigrationRequest{DiffId: summary.GetDiffId(), SelectedChangeIds: selectable, Confirmed: true})
			if err != nil || applied.GetError() != nil {
				t.Fatalf("apply %v: %v %v", selectable, err, applied.GetError())
			}
			if again := env.diffSides(t, src, tgt); again.GetChangeCount() != 0 {
				t.Fatalf("re-diff not empty: %v", env.changeIDs(t, again.GetDiffId()))
			}
		})
	}
}

func TestIntegration_CompareSchema_FailureReporting(t *testing.T) {
	for _, c := range compareCells() {
		t.Run(c.name, func(t *testing.T) {
			env, src, tgt, admin := setupCompareCell(t, c)
			execAll(t, admin, []string{
				"INSERT INTO " + c.qualify(tgt, "customers") + " (id, name) VALUES (1, 'dup')",
				"INSERT INTO " + c.qualify(tgt, "customers") + " (id, name) VALUES (2, 'dup')",
			})
			execAll(t, admin, []string{"ALTER TABLE " + c.qualify(src, "customers") + " ADD CONSTRAINT customers_name_uq UNIQUE (name)"})
			summary := env.diffSides(t, src, tgt)
			resp, _ := env.svc.ApplyMigration(context.Background(), &pb.ApplyMigrationRequest{
				DiffId: summary.GetDiffId(), SelectedChangeIds: env.changeIDs(t, summary.GetDiffId()), Confirmed: true})
			if resp.GetError() == nil {
				t.Fatalf("duplicate names must fail the unique constraint: %+v", resp)
			}
			t.Log(fmt.Sprintf("executed %d of %d: %s / %s", resp.GetExecuted(), resp.GetTotal(), resp.GetError().GetMessage(), resp.GetError().GetHint()))
			switch {
			case c.transactonal && resp.GetExecuted() != 0:
				t.Errorf("transactional dialect left %d statements applied", resp.GetExecuted())
			case !c.transactonal && (resp.GetExecuted() == 0 || resp.GetExecuted() >= resp.GetTotal()):
				t.Errorf("partial run must report 0 < executed < total, got %d of %d", resp.GetExecuted(), resp.GetTotal())
			case !c.transactonal && !strings.Contains(resp.GetError().GetHint(), "cannot be rolled back"):
				t.Errorf("hint = %q", resp.GetError().GetHint())
			}
		})
	}
}

func TestIntegration_CompareSchema_RefusesMissingSchemaAndOtherDatabase(t *testing.T) {
	for _, c := range compareCells() {
		t.Run(c.name, func(t *testing.T) {
			env, src, tgt, _ := setupCompareCell(t, c)
			run := func(source, target *pb.CompareSide) *pb.CompareError {
				stream := &diffStream{ctx: context.Background()}
				if err := env.svc.StartSchemaDiff(&pb.StartSchemaDiffRequest{Source: source, Target: target}, stream); err != nil {
					t.Fatal(err)
				}
				return stream.events[len(stream.events)-1].GetError()
			}
			typo := run(&pb.CompareSide{ConnectionId: "src", Schema: src + "_typo"}, &pb.CompareSide{ConnectionId: "tgt", Schema: tgt})
			if typo.GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID || !strings.Contains(typo.GetMessage(), "does not exist") {
				t.Fatalf("missing source schema: %+v", typo)
			}
			if c.engineID == mysql.IDMySQL || c.engineID == mysql.IDMariaDB {
				return
			}
			other := run(&pb.CompareSide{ConnectionId: "src", Schema: src, Database: "some_other_db"}, &pb.CompareSide{ConnectionId: "tgt", Schema: tgt})
			if other.GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID || !strings.Contains(other.GetMessage(), "some_other_db") {
				t.Fatalf("other database: %+v", other)
			}
		})
	}
}
