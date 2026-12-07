//go:build integration

package datacompare

import (
	"context"
	"fmt"
	"math/rand/v2"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/mongo"
	"github.com/doubledare704/queravue/core/internal/engine/mssql"
	"github.com/doubledare704/queravue/core/internal/engine/mysql"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// sqlCell is one engine plus a scratch namespace that only this test creates and drops.
type sqlCell struct {
	id      string
	connect func(ctx context.Context) (engine.Conn, error)
	create  func(ns string) string
	drop    func(ns string) string
	ref     func(ns, table string) *pb.TableRef
}

func sqlCells() []sqlCell {
	return []sqlCell{
		{
			id: postgres.IDPostgres,
			connect: func(ctx context.Context) (engine.Conn, error) {
				return postgres.New(postgres.VariantPostgres).Connect(ctx, engine.Config{EngineID: postgres.IDPostgres, Params: map[string]string{
					postgres.ParamHost: "127.0.0.1", postgres.ParamPort: "5432", postgres.ParamUser: "queravue", postgres.ParamDatabase: "queravue",
				}}, engine.NewSecret("queravue"))
			},
			create: func(ns string) string { return `CREATE SCHEMA "` + ns + `"` },
			drop:   func(ns string) string { return `DROP SCHEMA IF EXISTS "` + ns + `" CASCADE` },
			ref:    func(ns, table string) *pb.TableRef { return &pb.TableRef{Schema: ns, Table: table} },
		},
		{
			id: mysql.IDMySQL,
			connect: func(ctx context.Context) (engine.Conn, error) {
				return mysql.New(mysql.VariantMySQL).Connect(ctx, engine.Config{EngineID: mysql.IDMySQL, Params: map[string]string{
					mysql.ParamHost: "127.0.0.1", mysql.ParamPort: "3306", mysql.ParamUser: "root",
				}}, engine.NewSecret("queravue"))
			},
			create: func(ns string) string { return "CREATE DATABASE `" + ns + "`" },
			drop:   func(ns string) string { return "DROP DATABASE IF EXISTS `" + ns + "`" },
			ref:    func(ns, table string) *pb.TableRef { return &pb.TableRef{Database: ns, Schema: ns, Table: table} },
		},
		{
			id: mssql.ID,
			connect: func(ctx context.Context) (engine.Conn, error) {
				return mssql.New().Connect(ctx, engine.Config{EngineID: mssql.ID, Params: map[string]string{
					mssql.ParamHost: "127.0.0.1", mssql.ParamPort: "1433", mssql.ParamUser: "sa", mssql.ParamDatabase: "queravue",
					mssql.ParamEncrypt: "required", mssql.ParamTrust: "true",
				}}, engine.NewSecret("Queravue_dev1"))
			},
			create: func(ns string) string { return "CREATE SCHEMA [" + ns + "]" },
			drop:   func(ns string) string { return "DROP SCHEMA IF EXISTS [" + ns + "]" },
			ref:    func(ns, table string) *pb.TableRef { return &pb.TableRef{Schema: ns, Table: table} },
		},
	}
}

func (c sqlCell) qualified(ns, table string) string {
	switch c.id {
	case mysql.IDMySQL:
		return "`" + ns + "`.`" + table + "`"
	case mssql.ID:
		return "[" + ns + "].[" + table + "]"
	}
	return `"` + ns + `"."` + table + `"`
}

// scratch connects, creates a uniquely named namespace and drops it with its table at cleanup.
func (c sqlCell) scratch(t *testing.T, tables ...string) (conn engine.Conn, ns string) {
	t.Helper()
	conn, err := c.connect(t.Context())
	if err != nil {
		t.Skipf("%s unavailable: %v", c.id, err)
	}
	ns = fmt.Sprintf("qv_dd_%x", rand.Uint32())
	t.Cleanup(func() {
		for _, table := range tables {
			mustExecNoFail(conn, "DROP TABLE IF EXISTS "+c.qualified(ns, table))
		}
		mustExecNoFail(conn, c.drop(ns))
		_ = conn.Close()
	})
	mustExec(t, conn, c.create(ns))
	return conn, ns
}

func mustExecNoFail(conn engine.Conn, statement string) {
	executor, _ := engine.As[engine.Executor](conn)
	_, _ = executor.Execute(context.Background(), engine.Statement{SQL: statement}, nullSink{})
}

func (c sqlCell) seed(t *testing.T, conn engine.Conn, ns, table string, rows [][3]string) {
	t.Helper()
	name := c.qualified(ns, table)
	mustExec(t, conn, "CREATE TABLE "+name+" (id BIGINT NOT NULL PRIMARY KEY, name VARCHAR(40), qty INT)")
	mustExec(t, conn, divergence{}.insertStatements(name, rows)...)
}

func TestIntegrationExactCountsPerEngine(t *testing.T) {
	d := generateDivergence(11, 25000)
	for _, cell := range sqlCells() {
		t.Run(cell.id, func(t *testing.T) {
			sourceConn, ns := cell.scratch(t, "src", "dst")
			targetConn, err := cell.connect(t.Context())
			if err != nil {
				t.Fatal(err)
			}
			t.Cleanup(func() { _ = targetConn.Close() })
			cell.seed(t, sourceConn, ns, "src", d.sourceRows)
			cell.seed(t, sourceConn, ns, "dst", d.targetRows)
			spec := &pb.TablePair{Source: cell.ref(ns, "src"), Target: cell.ref(ns, "dst")}
			got, err := runPair(t, endpoint(t, cell.id, sourceConn, spec.Source), endpoint(t, cell.id, targetConn, spec.Target), spec)
			if err != nil {
				t.Fatal(err)
			}
			if got != d.want {
				t.Fatalf("counts %+v, generated %+v", got, d.want)
			}
		})
	}
}

func TestIntegrationCrossEnginePostgresToMySQLIntegerKey(t *testing.T) {
	d := generateDivergence(12, 15000)
	pg, my := sqlCells()[0], sqlCells()[1]
	pgConn, pgNS := pg.scratch(t, "src")
	myConn, myNS := my.scratch(t, "dst")
	pg.seed(t, pgConn, pgNS, "src", d.sourceRows)
	my.seed(t, myConn, myNS, "dst", d.targetRows)
	spec := &pb.TablePair{Source: pg.ref(pgNS, "src"), Target: my.ref(myNS, "dst")}
	got, err := runPair(t, endpoint(t, pg.id, pgConn, spec.Source), endpoint(t, my.id, myConn, spec.Target), spec)
	if err != nil {
		t.Fatal(err)
	}
	if got != d.want {
		t.Fatalf("counts %+v, generated %+v", got, d.want)
	}
}

func TestIntegrationTextKeyRefusedAcrossEngines(t *testing.T) {
	pg, my := sqlCells()[0], sqlCells()[1]
	pgConn, pgNS := pg.scratch(t, "slugs")
	myConn, myNS := my.scratch(t, "slugs")
	mustExec(t, pgConn, "CREATE TABLE "+pg.qualified(pgNS, "slugs")+" (slug VARCHAR(20) NOT NULL PRIMARY KEY, qty INT)")
	mustExec(t, myConn, "CREATE TABLE "+my.qualified(myNS, "slugs")+" (slug VARCHAR(20) NOT NULL PRIMARY KEY, qty INT)")
	spec := &pb.TablePair{Source: pg.ref(pgNS, "slugs"), Target: my.ref(myNS, "slugs")}
	_, err := runPair(t, endpoint(t, pg.id, pgConn, spec.Source), endpoint(t, my.id, myConn, spec.Target), spec)
	if !isKind(err, datadiff.ErrTypesNotComparable) {
		t.Fatalf("want TYPES_NOT_COMPARABLE, got %v", err)
	}
}

func TestIntegrationUnmappedColumnsRefused(t *testing.T) {
	for _, cell := range sqlCells() {
		t.Run(cell.id, func(t *testing.T) {
			conn, ns := cell.scratch(t, "src", "dst")
			cell.seed(t, conn, ns, "src", nil)
			mustExec(t, conn, "CREATE TABLE "+cell.qualified(ns, "dst")+" (id BIGINT NOT NULL PRIMARY KEY, name VARCHAR(40), qty INT, extra INT)")
			spec := &pb.TablePair{Source: cell.ref(ns, "src"), Target: cell.ref(ns, "dst")}
			_, err := runPair(t, endpoint(t, cell.id, conn, spec.Source), endpoint(t, cell.id, conn, spec.Target), spec)
			if !isKind(err, datadiff.ErrUnmappedColumns) {
				t.Fatalf("want UNMAPPED_COLUMNS, got %v", err)
			}
		})
	}
}

func TestIntegrationProductionReadsInReadOnlyTransaction(t *testing.T) {
	for _, cell := range sqlCells()[:2] {
		t.Run(cell.id, func(t *testing.T) {
			conn, ns := cell.scratch(t, "src", "dst")
			cell.seed(t, conn, ns, "src", [][3]string{{"1", "a", "1"}})
			cell.seed(t, conn, ns, "dst", [][3]string{{"1", "a", "2"}})
			spec := &pb.TablePair{Source: cell.ref(ns, "src"), Target: cell.ref(ns, "dst")}
			source, target := endpoint(t, cell.id, conn, spec.Source), endpoint(t, cell.id, conn, spec.Target)
			source.Production, target.Production = true, true
			pair, err := NewPair(t.Context(), spec, source, target)
			if err != nil {
				t.Fatal(err)
			}
			end, err := pair.Open(t.Context())
			if err != nil {
				t.Fatal(err)
			}
			write := "INSERT INTO " + cell.qualified(ns, "src") + " (id, name, qty) VALUES (2, 'b', 2)"
			executor, _ := engine.As[engine.Executor](conn)
			if _, err := executor.Execute(t.Context(), engine.Statement{SQL: write}, nullSink{}); err == nil {
				t.Fatal("a write succeeded while the scan transaction was open")
			}
			end()
			if _, err := executor.Execute(t.Context(), engine.Statement{SQL: write}, nullSink{}); err != nil {
				t.Fatalf("the read-only transaction was not rolled back: %v", err)
			}
		})
	}
}

func TestIntegrationMongoExactCounts(t *testing.T) {
	ctx := t.Context()
	conn, err := mongo.New(mongo.VariantMongoDB).Connect(ctx, engine.Config{EngineID: mongo.ID, Params: map[string]string{
		mongo.ParamHosts: "127.0.0.1:27017", mongo.ParamReplicaSet: "rs0", mongo.ParamDirect: "false",
	}}, engine.Secret{})
	if err != nil {
		t.Skipf("mongo unavailable: %v", err)
	}
	database := fmt.Sprintf("qv_dd_%x", rand.Uint32())
	t.Cleanup(func() {
		_, _ = conn.(engine.ShellBackend).RunCommand(context.Background(), database, `{"dropDatabase":1}`)
		_ = conn.Close()
	})
	d := generateDivergence(13, 12000)
	store, _ := engine.As[engine.DocumentStore](conn)
	insert := func(collection string, rows [][3]string) {
		for start := 0; start < len(rows); start += 400 {
			var docs []engine.Document
			for _, row := range rows[start:min(start+400, len(rows))] {
				docs = append(docs, fmt.Sprintf(`{"_id":{"$numberLong":"%s"},"name":"%s","qty":{"$numberInt":"%s"}}`, row[0], row[1], row[2]))
			}
			if _, err := store.Insert(ctx, database, collection, docs, engine.WriteOptions{}); err != nil {
				t.Fatal(err)
			}
		}
	}
	insert("src", d.sourceRows)
	insert("dst", d.targetRows)
	spec := &pb.TablePair{Source: &pb.TableRef{Database: database, Table: "src"}, Target: &pb.TableRef{Database: database, Table: "dst"}}
	mongoEndpoint := func(ref *pb.TableRef) Endpoint {
		return Endpoint{
			EngineID: mongo.ID, Conn: conn, Table: ref,
			Begin: func(ctx context.Context) (context.Context, func(), error) { return ctx, func() {}, nil },
		}
	}
	got, err := runPair(t, mongoEndpoint(spec.Source), mongoEndpoint(spec.Target), spec)
	if err != nil {
		t.Fatal(err)
	}
	if got != d.want {
		t.Fatalf("counts %+v, generated %+v", got, d.want)
	}
}

func isKind(err, target error) bool {
	return err != nil && strings.Contains(err.Error(), target.Error())
}
