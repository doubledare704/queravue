package datasync

import (
	"context"
	"database/sql"
	"errors"
	"path/filepath"
	"testing"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestApplyInTransactionConflictDetection(t *testing.T) {
	dir := t.TempDir()
	srcPath := filepath.Join(dir, "src.db")
	dstPath := filepath.Join(dir, "dst.db")
	_ = srcPath
	store, pairs := openSQLitePair(t,
		[]string{`CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT)`, `INSERT INTO items VALUES (1, 'new')`},
		[]string{`CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT)`, `INSERT INTO items VALUES (1, 'old')`},
		[]*pb.TablePair{{Source: &pb.TableRef{Table: "items"}, Target: &pb.TableRef{Table: "items"}}},
	)
	dstDBPath := pairs[0].(datacompare.SQLSyncAccess).SideEndpoint(datadiff.Target).Conn
	_ = dstDBPath

	// Mutate target right before the write transaction opens, after fromRows was read.
	ex, _ := engine.As[engine.Executor](pairs[0].(datacompare.SQLSyncAccess).SideEndpoint(datadiff.Target).Conn)
	beforeTargetTx = func() {
		beforeTargetTx = nil
		_, _ = ex.Execute(context.Background(), engine.Statement{SQL: `UPDATE items SET name = 'concurrent' WHERE id = 1`}, discardSink{})
	}
	t.Cleanup(func() { beforeTargetTx = nil })

	res, err := Apply(context.Background(), store, pairs, []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_CHANGED}}}, ApplyOptions{
		Direction: SourceToTarget, Confirmed: true,
	}, nil)
	if err != nil {
		t.Fatalf("unexpected error: %v", err)
	}
	if res.Conflicts != 1 || res.Updated != 0 {
		t.Fatalf("expected 1 conflict and 0 updated, got %+v", res)
	}
	_ = dstPath
	_ = sql.Open
}

func TestApplyIncludeDeletesFalseBehavior(t *testing.T) {
	store, pairs := openSQLitePair(t,
		[]string{`CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT)`, `INSERT INTO items VALUES (1, 'a')`},
		[]string{`CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT)`, `INSERT INTO items VALUES (2, 'b')`},
		[]*pb.TablePair{{Source: &pb.TableRef{Table: "items"}, Target: &pb.TableRef{Table: "items"}}},
	)

	// Wildcard UNSPECIFIED with IncludeDeletes=false skips deletes cleanly on dry_run and apply.
	wild := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_UNSPECIFIED}}}
	dry, err := Apply(context.Background(), store, pairs, wild, ApplyOptions{Direction: SourceToTarget, DryRun: true, IncludeDeletes: false}, nil)
	if err != nil || dry.Inserted != 1 || dry.Deleted != 0 || dry.Total != 1 {
		t.Fatalf("unexpected dry_run result: %+v err=%v", dry, err)
	}
	res, err := Apply(context.Background(), store, pairs, wild, ApplyOptions{Direction: SourceToTarget, IncludeDeletes: false, Confirmed: true}, nil)
	if err != nil || res.Inserted != 1 || res.Deleted != 0 {
		t.Fatalf("unexpected apply result: %+v err=%v", res, err)
	}

	// Explicit ONLY_TARGET with IncludeDeletes=false still refuses with ErrConfirmationRequired.
	explicitDel := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_TARGET}}}
	_, err = Apply(context.Background(), store, pairs, explicitDel, ApplyOptions{Direction: SourceToTarget, IncludeDeletes: false, Confirmed: true}, nil)
	if !errors.Is(err, ErrConfirmationRequired) {
		t.Fatalf("expected ErrConfirmationRequired for explicit delete, got %v", err)
	}
}

type fakeMongoConn struct {
	engine.Conn
	failAt int
	calls  int
	writes []engine.BulkWriteOp
}

func (f *fakeMongoConn) BulkWrite(_ context.Context, _, _ string, ops []engine.BulkWriteOp) (uint64, error) {
	f.calls++
	if f.failAt > 0 && f.calls == 1 && len(ops) > f.failAt {
		f.writes = append(f.writes, ops[:f.failAt]...)
		return uint64(f.failAt), engine.Errorf(engine.KindInvalidConfig, "mongo", "bulk_write", "duplicate key")
	}
	f.writes = append(f.writes, ops...)
	return uint64(len(ops)), nil
}

type fakeMongoPair struct {
	datacompare.Pair
	toConn engine.Conn
	docs   map[string]engine.Document
}

func (p *fakeMongoPair) SideEndpoint(datadiff.Side) datacompare.Endpoint {
	return datacompare.Endpoint{
		EngineID: "mongo",
		Conn:     p.toConn,
		Table:    &pb.TableRef{Database: "db", Table: "coll"},
		Begin:    func(ctx context.Context) (context.Context, func(), error) { return ctx, func() {}, nil },
	}
}

func (*fakeMongoPair) Ignored(datadiff.Side) []string { return nil }

func (p *fakeMongoPair) Documents(_ context.Context, side datadiff.Side, keys [][]string) (map[string]engine.Document, error) {
	if side == datadiff.Target {
		return map[string]engine.Document{}, nil
	}
	out := make(map[string]engine.Document)
	for _, k := range keys {
		id := datacompare.KeyID(k)
		if d, ok := p.docs[id]; ok {
			out[id] = d
		}
	}
	return out, nil
}

func (*fakeMongoPair) HashDoc(_ datadiff.Side, doc engine.Document) (datadiff.Document, error) {
	return datadiff.HashDocument(doc, nil)
}

func (*fakeMongoPair) EncodeKey(texts []string) ([]byte, error) {
	return datadiff.EncodeDocumentID(texts[0])
}

func TestApplyMongoPartialBulkWriteResume(t *testing.T) {
	store, err := datadiff.CreateStore(context.Background(), t.TempDir(), 0)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })

	docs := map[string]engine.Document{
		"1": `{"_id":1,"v":"a"}`,
		"2": `{"_id":2,"v":"b"}`,
		"3": `{"_id":3,"v":"c"}`,
	}
	var entries []datadiff.Entry
	for _, id := range []string{"1", "2", "3"} {
		hd, err := datadiff.HashDocument(docs[id], nil)
		if err != nil {
			t.Fatal(err)
		}
		entries = append(entries, datadiff.Entry{Key: hd.Key, Hash: hd.Hash})
	}
	span := datadiff.Range{Pair: 0, Ordinal: 0}
	if err := store.Insert(context.Background(), span, datadiff.Source, entries); err != nil {
		t.Fatal(err)
	}
	if _, err := store.FinalizeRange(context.Background(), span); err != nil {
		t.Fatal(err)
	}

	mc := &fakeMongoConn{failAt: 2}
	pair := &fakeMongoPair{toConn: mc, docs: docs}
	sels := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}}}

	res1, err1 := Apply(context.Background(), store, []datacompare.Pair{pair}, sels, ApplyOptions{Direction: SourceToTarget, Confirmed: true}, nil)
	if err1 == nil || res1.Inserted != 2 {
		t.Fatalf("expected 2 committed before failure, got res=%+v err=%v", res1, err1)
	}

	res2, err2 := Apply(context.Background(), store, []datacompare.Pair{pair}, sels, ApplyOptions{Direction: SourceToTarget, Confirmed: true}, nil)
	if err2 != nil || res2.Inserted != 1 || res2.Conflicts != 0 {
		t.Fatalf("expected 1 remaining insert on resume with 0 conflicts, got res=%+v err=%v", res2, err2)
	}
}
