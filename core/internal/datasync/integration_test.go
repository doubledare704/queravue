//go:build integration

package datasync

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"math/rand/v2"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/mongo"
	"github.com/doubledare704/queravue/core/internal/engine/mssql"
	"github.com/doubledare704/queravue/core/internal/engine/mysql"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

type intCell struct {
	id      string
	dialect sqldialect.Dialect
	connect func(context.Context) (engine.Conn, error)
	create  func(string) string
	drop    func(string) string
	ref     func(string, string) *pb.TableRef
	qual    func(string, string) string
	oracle  func(string) string
}

func intCells() []intCell {
	return []intCell{
		{
			id:      postgres.IDPostgres,
			dialect: sqldialect.Postgres,
			connect: func(ctx context.Context) (engine.Conn, error) {
				return postgres.New(postgres.VariantPostgres).Connect(ctx, engine.Config{EngineID: postgres.IDPostgres, Params: map[string]string{
					postgres.ParamHost: "127.0.0.1", postgres.ParamPort: "5432", postgres.ParamUser: "queravue", postgres.ParamDatabase: "queravue",
				}}, engine.NewSecret("queravue"))
			},
			create: func(ns string) string { return `CREATE SCHEMA "` + ns + `"` },
			drop:   func(ns string) string { return `DROP SCHEMA IF EXISTS "` + ns + `" CASCADE` },
			ref:    func(ns, tbl string) *pb.TableRef { return &pb.TableRef{Schema: ns, Table: tbl} },
			qual:   func(ns, tbl string) string { return `"` + ns + `"."` + tbl + `"` },
			oracle: func(q string) string {
				return `SELECT md5(string_agg(id::text || ':' || COALESCE(name, '<N>') || ':' || COALESCE(qty::text, '<N>'), '|' ORDER BY id)) FROM ` + q
			},
		},
		{
			id:      mysql.IDMySQL,
			dialect: sqldialect.MySQL,
			connect: func(ctx context.Context) (engine.Conn, error) {
				return mysql.New(mysql.VariantMySQL).Connect(ctx, engine.Config{EngineID: mysql.IDMySQL, Params: map[string]string{
					mysql.ParamHost: "127.0.0.1", mysql.ParamPort: "3306", mysql.ParamUser: "root",
				}}, engine.NewSecret("queravue"))
			},
			create: func(ns string) string { return "CREATE DATABASE `" + ns + "`" },
			drop:   func(ns string) string { return "DROP DATABASE IF EXISTS `" + ns + "`" },
			ref:    func(ns, tbl string) *pb.TableRef { return &pb.TableRef{Database: ns, Schema: ns, Table: tbl} },
			qual:   func(ns, tbl string) string { return "`" + ns + "`.`" + tbl + "`" },
			oracle: func(q string) string {
				return "SELECT MD5(GROUP_CONCAT(CONCAT(id, ':', COALESCE(name, '<N>'), ':', COALESCE(qty, '<N>')) ORDER BY id SEPARATOR '|')) FROM " + q
			},
		},
		{
			id:      mssql.ID,
			dialect: sqldialect.MSSQL,
			connect: func(ctx context.Context) (engine.Conn, error) {
				return mssql.New().Connect(ctx, engine.Config{EngineID: mssql.ID, Params: map[string]string{
					mssql.ParamHost: "127.0.0.1", mssql.ParamPort: "1433", mssql.ParamUser: "sa", mssql.ParamDatabase: "queravue",
					mssql.ParamEncrypt: "required", mssql.ParamTrust: "true",
				}}, engine.NewSecret("Queravue_dev1"))
			},
			create: func(ns string) string { return "CREATE SCHEMA [" + ns + "]" },
			drop:   func(ns string) string { return "DROP SCHEMA IF EXISTS [" + ns + "]" },
			ref:    func(ns, tbl string) *pb.TableRef { return &pb.TableRef{Schema: ns, Table: tbl} },
			qual:   func(ns, tbl string) string { return "[" + ns + "].[" + tbl + "]" },
			oracle: func(q string) string {
				return "SELECT CAST(CHECKSUM_AGG(BINARY_CHECKSUM(id, name, qty)) AS VARCHAR(64)) FROM " + q
			},
		},
	}
}

type strSink struct{ val string }

func (*strSink) Columns([]engine.Column) error { return nil }
func (s *strSink) Batch(rows [][]engine.Value) error {
	if len(rows) > 0 && len(rows[0]) > 0 {
		s.val = rows[0][0].Str
	}
	return nil
}

func execSQL(t *testing.T, conn engine.Conn, stmts ...string) {
	t.Helper()
	ex, _ := engine.As[engine.Executor](conn)
	for _, s := range stmts {
		if _, err := ex.Execute(t.Context(), engine.Statement{SQL: s}, discardSink{}); err != nil {
			t.Fatalf("exec %q: %v", s, err)
		}
	}
}

func TestIntegrationSQLRoundTripAndOracle(t *testing.T) {
	for _, cell := range intCells() {
		t.Run(cell.id, func(t *testing.T) {
			srcConn, err := cell.connect(t.Context())
			if err != nil {
				t.Skipf("%s unavailable: %v", cell.id, err)
			}
			dstConn, err := cell.connect(t.Context())
			if err != nil {
				_ = srcConn.Close()
				t.Fatal(err)
			}
			ns := fmt.Sprintf("qv_ds_%x", rand.Uint32())
			t.Cleanup(func() {
				ex, _ := engine.As[engine.Executor](srcConn)
				_, _ = ex.Execute(context.Background(), engine.Statement{SQL: "DROP TABLE IF EXISTS " + cell.qual(ns, "src")}, discardSink{})
				_, _ = ex.Execute(context.Background(), engine.Statement{SQL: "DROP TABLE IF EXISTS " + cell.qual(ns, "dst")}, discardSink{})
				_, _ = ex.Execute(context.Background(), engine.Statement{SQL: cell.drop(ns)}, discardSink{})
				_ = srcConn.Close()
				_ = dstConn.Close()
			})
			execSQL(t, srcConn, cell.create(ns))
			srcTbl, dstTbl := cell.qual(ns, "src"), cell.qual(ns, "dst")
			execSQL(t, srcConn,
				"CREATE TABLE "+srcTbl+" (id BIGINT NOT NULL PRIMARY KEY, name VARCHAR(40), qty INT)",
				"CREATE TABLE "+dstTbl+" (id BIGINT NOT NULL PRIMARY KEY, name VARCHAR(40), qty INT)",
				"INSERT INTO "+srcTbl+" VALUES (1, 'a', 10), (2, 'café', 20), (3, NULL, 30), (4, '', 40)",
				"INSERT INTO "+dstTbl+" VALUES (1, 'a', 10), (2, 'café', 99), (4, '', 40), (5, 'extra', 50)",
			)

			begin := func(ctx context.Context) (context.Context, func(), error) { return ctx, func() {}, nil }
			spec := &pb.TablePair{Source: cell.ref(ns, "src"), Target: cell.ref(ns, "dst")}
			pair, err := datacompare.NewPair(t.Context(), spec,
				datacompare.Endpoint{EngineID: cell.id, Conn: srcConn, Dialect: cell.dialect, Table: spec.Source, Begin: begin},
				datacompare.Endpoint{EngineID: cell.id, Conn: dstConn, Dialect: cell.dialect, Table: spec.Target, Begin: begin},
			)
			if err != nil {
				t.Fatal(err)
			}
			store, err := datadiff.CreateStore(t.Context(), t.TempDir(), 0)
			if err != nil {
				t.Fatal(err)
			}
			t.Cleanup(func() { _ = store.Close() })
			if _, err := datacompare.Run(t.Context(), store, 0, pair, func(uint64, uint64) error { return nil }); err != nil {
				t.Fatal(err)
			}

			sels := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_UNSPECIFIED}}}
			res, err := Apply(t.Context(), store, []datacompare.Pair{pair}, sels, ApplyOptions{
				Direction: SourceToTarget, IncludeDeletes: true, Confirmed: true,
			}, nil)
			if err != nil {
				t.Fatal(err)
			}
			if res.Inserted != 1 || res.Updated != 1 || res.Deleted != 1 {
				t.Fatalf("unexpected apply counts: %+v", res)
			}

			// Re-diff must be empty.
			store2, err := datadiff.CreateStore(t.Context(), t.TempDir(), 0)
			if err != nil {
				t.Fatal(err)
			}
			t.Cleanup(func() { _ = store2.Close() })
			after, err := datacompare.Run(t.Context(), store2, 0, pair, func(uint64, uint64) error { return nil })
			if err != nil {
				t.Fatal(err)
			}
			if after.OnlySource != 0 || after.OnlyTarget != 0 || after.Changed != 0 || after.Same != 4 {
				t.Fatalf("re-diff not empty: %+v", after)
			}

			// Independent DB oracle hash must match.
			ex, _ := engine.As[engine.Executor](srcConn)
			var sHash, dHash strSink
			if _, err := ex.Execute(t.Context(), engine.Statement{SQL: cell.oracle(srcTbl)}, &sHash); err != nil {
				t.Fatal(err)
			}
			if _, err := ex.Execute(t.Context(), engine.Statement{SQL: cell.oracle(dstTbl)}, &dHash); err != nil {
				t.Fatal(err)
			}
			if sHash.val == "" || sHash.val != dHash.val {
				t.Fatalf("oracle mismatch: src=%q dst=%q", sHash.val, dHash.val)
			}
		})
	}
}

func TestIntegrationPostgresIdentityAndCycle(t *testing.T) {
	cell := intCells()[0]
	conn, err := cell.connect(t.Context())
	if err != nil {
		t.Skipf("postgres unavailable: %v", err)
	}
	ns := fmt.Sprintf("qv_ds_pg_%x", rand.Uint32())
	t.Cleanup(func() {
		ex, _ := engine.As[engine.Executor](conn)
		_, _ = ex.Execute(context.Background(), engine.Statement{SQL: cell.drop(ns)}, discardSink{})
		_ = conn.Close()
	})
	execSQL(t, conn, cell.create(ns))
	srcTbl, dstTbl := cell.qual(ns, "src_id"), cell.qual(ns, "dst_id")
	execSQL(t, conn,
		"CREATE TABLE "+srcTbl+" (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, parent_id INT REFERENCES "+srcTbl+"(id) DEFERRABLE INITIALLY IMMEDIATE, name TEXT, upper_name TEXT GENERATED ALWAYS AS (upper(name)) STORED)",
		"CREATE TABLE "+dstTbl+" (id INT GENERATED ALWAYS AS IDENTITY PRIMARY KEY, parent_id INT REFERENCES "+dstTbl+"(id) DEFERRABLE INITIALLY IMMEDIATE, name TEXT, upper_name TEXT GENERATED ALWAYS AS (upper(name)) STORED)",
		"SET CONSTRAINTS ALL DEFERRED",
	)
	execSQL(t, conn,
		"INSERT INTO "+srcTbl+" (id, parent_id, name) OVERRIDING SYSTEM VALUE VALUES (10, 20, 'alpha'), (20, 10, 'beta')",
	)
	begin := func(ctx context.Context) (context.Context, func(), error) { return ctx, func() {}, nil }
	spec := &pb.TablePair{Source: cell.ref(ns, "src_id"), Target: cell.ref(ns, "dst_id")}
	pair, err := datacompare.NewPair(t.Context(), spec,
		datacompare.Endpoint{EngineID: cell.id, Conn: conn, Dialect: cell.dialect, Table: spec.Source, Begin: begin},
		datacompare.Endpoint{EngineID: cell.id, Conn: conn, Dialect: cell.dialect, Table: spec.Target, Begin: begin},
	)
	if err != nil {
		t.Fatal(err)
	}
	store, err := datadiff.CreateStore(t.Context(), t.TempDir(), 0)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })
	if _, err := datacompare.Run(t.Context(), store, 0, pair, func(uint64, uint64) error { return nil }); err != nil {
		t.Fatal(err)
	}
	res, err := Apply(t.Context(), store, []datacompare.Pair{pair}, []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}}}, ApplyOptions{
		Direction: SourceToTarget, Confirmed: true,
	}, nil)
	if err != nil || res.Inserted != 2 {
		t.Fatalf("pg identity+cycle apply failed: res=%+v err=%v", res, err)
	}
	// Inserting a new row without id must get id > 20 because setval ran.
	execSQL(t, conn, "INSERT INTO "+dstTbl+" (parent_id, name) VALUES (10, 'gamma')")
	var maxID strSink
	ex, _ := engine.As[engine.Executor](conn)
	if _, err := ex.Execute(t.Context(), engine.Statement{SQL: "SELECT MAX(id)::text FROM " + dstTbl}, &maxID); err != nil {
		t.Fatal(err)
	}
	if maxID.val != "21" {
		t.Fatalf("expected sequence reset to 21, got %s", maxID.val)
	}

	// Also verify classic SERIAL column sequence reset.
	srcSer, dstSer := cell.qual(ns, "src_ser"), cell.qual(ns, "dst_ser")
	execSQL(t, conn,
		"CREATE TABLE "+srcSer+" (id SERIAL PRIMARY KEY, name TEXT)",
		"CREATE TABLE "+dstSer+" (id SERIAL PRIMARY KEY, name TEXT)",
		"INSERT INTO "+srcSer+" (id, name) VALUES (15, 's1')",
	)
	serSpec := &pb.TablePair{Source: cell.ref(ns, "src_ser"), Target: cell.ref(ns, "dst_ser")}
	serPair, err := datacompare.NewPair(t.Context(), serSpec,
		datacompare.Endpoint{EngineID: cell.id, Conn: conn, Dialect: cell.dialect, Table: serSpec.Source, Begin: begin},
		datacompare.Endpoint{EngineID: cell.id, Conn: conn, Dialect: cell.dialect, Table: serSpec.Target, Begin: begin},
	)
	if err != nil {
		t.Fatal(err)
	}
	serStore, err := datadiff.CreateStore(t.Context(), t.TempDir(), 0)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = serStore.Close() })
	if _, err := datacompare.Run(t.Context(), serStore, 0, serPair, func(uint64, uint64) error { return nil }); err != nil {
		t.Fatal(err)
	}
	if _, err := Apply(t.Context(), serStore, []datacompare.Pair{serPair}, []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}}}, ApplyOptions{
		Direction: SourceToTarget, Confirmed: true,
	}, nil); err != nil {
		t.Fatal(err)
	}
	execSQL(t, conn, "INSERT INTO "+dstSer+" (name) VALUES ('s2')")
	var serMax strSink
	if _, err := ex.Execute(t.Context(), engine.Statement{SQL: "SELECT MAX(id)::text FROM " + dstSer}, &serMax); err != nil {
		t.Fatal(err)
	}
	if serMax.val != "16" {
		t.Fatalf("expected serial sequence reset to 16, got %s", serMax.val)
	}
}

func TestIntegrationMongoRoundTripAndOracle(t *testing.T) {
	ctx := t.Context()
	conn, err := mongo.New(mongo.VariantMongoDB).Connect(ctx, engine.Config{EngineID: mongo.ID, Params: map[string]string{
		mongo.ParamHosts: "127.0.0.1:27017", mongo.ParamReplicaSet: "rs0", mongo.ParamDirect: "false",
	}}, engine.Secret{})
	if err != nil {
		t.Skipf("mongo unavailable: %v", err)
	}
	database := fmt.Sprintf("qv_ds_%x", rand.Uint32())
	t.Cleanup(func() {
		_, _ = conn.(engine.ShellBackend).RunCommand(context.Background(), database, `{"dropDatabase":1}`)
		_ = conn.Close()
	})
	docs, _ := engine.As[engine.DocumentStore](conn)
	if _, err := docs.Insert(ctx, database, "src", []engine.Document{
		`{"_id":{"$numberInt":"1"},"name":"a","qty":{"$numberInt":"10"}}`,
		`{"_id":{"$numberInt":"2"},"name":"b","qty":{"$numberInt":"20"}}`,
	}, engine.WriteOptions{}); err != nil {
		t.Fatal(err)
	}
	if _, err := docs.Insert(ctx, database, "dst", []engine.Document{
		`{"_id":{"$numberInt":"1"},"name":"a","qty":{"$numberInt":"99"}}`,
		`{"_id":{"$numberInt":"3"},"name":"c","qty":{"$numberInt":"30"}}`,
	}, engine.WriteOptions{}); err != nil {
		t.Fatal(err)
	}

	begin := func(ctx context.Context) (context.Context, func(), error) { return ctx, func() {}, nil }
	spec := &pb.TablePair{Source: &pb.TableRef{Database: database, Table: "src"}, Target: &pb.TableRef{Database: database, Table: "dst"}}
	pair, err := datacompare.NewPair(ctx, spec,
		datacompare.Endpoint{EngineID: mongo.ID, Conn: conn, Table: spec.Source, Begin: begin},
		datacompare.Endpoint{EngineID: mongo.ID, Conn: conn, Table: spec.Target, Begin: begin},
	)
	if err != nil {
		t.Fatal(err)
	}
	store, err := datadiff.CreateStore(ctx, t.TempDir(), 0)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })
	if _, err := datacompare.Run(ctx, store, 0, pair, func(uint64, uint64) error { return nil }); err != nil {
		t.Fatal(err)
	}
	res, err := Apply(ctx, store, []datacompare.Pair{pair}, []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_UNSPECIFIED}}}, ApplyOptions{
		Direction: SourceToTarget, IncludeDeletes: true, Confirmed: true,
	}, nil)
	if err != nil || res.Inserted != 1 || res.Updated != 1 || res.Deleted != 1 {
		t.Fatalf("mongo apply failed: res=%+v err=%v", res, err)
	}

	hashColl := func(coll string) string {
		h := sha256.New()
		var lines []string
		_ = docs.Find(ctx, engine.FindOptions{Database: database, Collection: coll, Sort: `{"_id":1}`}, docFunc(func(batch []engine.Document) error {
			lines = append(lines, batch...)
			return nil
		}))
		h.Write([]byte(strings.Join(lines, "\n")))
		return hex.EncodeToString(h.Sum(nil))
	}
	if h1, h2 := hashColl("src"), hashColl("dst"); h1 != h2 {
		t.Fatalf("mongo oracle mismatch: %s != %s", h1, h2)
	}
}

type docFunc func([]engine.Document) error

func (f docFunc) Batch(docs []engine.Document) error { return f(docs) }
