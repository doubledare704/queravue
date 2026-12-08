package api_test

import (
	"bytes"
	"context"
	"database/sql"
	"log/slog"
	"strings"
	"testing"

	"google.golang.org/grpc"

	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

type applySyncStream struct {
	grpc.ServerStream
	ctx    context.Context
	events []*pb.ApplySyncResponse
}

func (s *applySyncStream) Context() context.Context {
	if s.ctx != nil {
		return s.ctx
	}
	return context.Background()
}

func (s *applySyncStream) Send(e *pb.ApplySyncResponse) error {
	s.events = append(s.events, e)
	return nil
}

func runDataDiff(t *testing.T, svc *compareEnv, pairs ...*pb.TablePair) (string, *pb.PairCounts) {
	t.Helper()
	svc.svc.SetStateDir(svc.stateDir)
	stream := &dataStream{}
	if len(pairs) == 0 {
		tbl := &pb.TableRef{Table: "items"}
		pairs = []*pb.TablePair{{Source: tbl, Target: tbl}}
	}
	req := &pb.StartDataDiffRequest{
		Source: &pb.CompareSide{ConnectionId: "src"},
		Target: &pb.CompareSide{ConnectionId: svc.target},
		Pairs:  pairs,
	}
	if err := svc.svc.StartDataDiff(req, stream); err != nil {
		t.Fatal(err)
	}
	var diffID string
	var counts *pb.PairCounts
	for _, ev := range stream.events {
		if ev.GetError() != nil {
			t.Fatalf("diff failed: %v", ev.GetError())
		}
		if ev.GetPairDone() != nil {
			counts = ev.GetPairDone()
		}
		if ev.GetDone() != nil {
			diffID = ev.GetDone().GetDiffId()
		}
	}
	return diffID, counts
}

func applySyncCall(t *testing.T, env compareEnv, req *pb.ApplySyncRequest) (*pb.ApplySyncResult, *pb.CompareError) {
	t.Helper()
	stream := &applySyncStream{}
	if err := env.svc.ApplySync(req, stream); err != nil {
		t.Fatalf("ApplySync gRPC error: %v", err)
	}
	var res *pb.ApplySyncResult
	var cerr *pb.CompareError
	for _, ev := range stream.events {
		if ev.GetResult() != nil {
			res = ev.GetResult()
		}
		if ev.GetError() != nil {
			cerr = ev.GetError()
		}
	}
	return res, cerr
}

func sqliteOracleHash(t *testing.T, dbPath, query string) string {
	t.Helper()
	db, err := sql.Open("sqlite", dbPath)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = db.Close() }()
	var out sql.NullString
	if err := db.QueryRow(query).Scan(&out); err != nil {
		t.Fatal(err)
	}
	return out.String
}

func TestSyncRoundTripAndOracleSQLite(t *testing.T) {
	env := compareSetup(t, false,
		[]string{itemsDDL, "INSERT INTO items VALUES (1,'a',10),(2,'b',20),(3,'c',30),(4,'d',40)"},
		[]string{itemsDDL, "INSERT INTO items VALUES (1,'a',10),(2,'b',99),(4,'d',40),(5,'e',50)"},
	)
	diffID, _ := runDataDiff(t, &env)
	sel := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_UNSPECIFIED}}}

	scriptResp, err := env.svc.BuildSyncScript(context.Background(), &pb.BuildSyncScriptRequest{
		DiffId: diffID, Selections: sel, IncludeDeletes: true,
	})
	if err != nil || scriptResp.GetError() != nil {
		t.Fatalf("BuildSyncScript failed: %v %v", err, scriptResp.GetError())
	}
	if scriptResp.GetReadAt() == nil || !strings.Contains(scriptResp.GetScript(), "INSERT INTO") || !strings.Contains(scriptResp.GetScript(), "UPDATE") || !strings.Contains(scriptResp.GetScript(), "DELETE FROM") {
		t.Fatalf("unexpected script:\n%s", scriptResp.GetScript())
	}

	res, cerr := applySyncCall(t, env, &pb.ApplySyncRequest{
		DiffId: diffID, Selections: sel, IncludeDeletes: true, Confirmed: true,
	})
	if cerr != nil {
		t.Fatalf("ApplySync error: %v", cerr)
	}
	if res.GetInserted() != 1 || res.GetUpdated() != 1 || res.GetDeleted() != 1 || res.GetConflicts() != 0 {
		t.Fatalf("unexpected apply counts: %+v", res)
	}

	// Re-diff must be empty.
	_, afterCounts := runDataDiff(t, &env)
	if afterCounts.GetOnlySource() != 0 || afterCounts.GetOnlyTarget() != 0 || afterCounts.GetChanged() != 0 || afterCounts.GetSame() != 4 {
		t.Fatalf("re-diff not empty: %+v", afterCounts)
	}

	// Independent database-side oracle check.
	srcPath := strings.TrimSuffix(env.targetFile, "tgt.db") + "src.db"
	oracleQ := `SELECT group_concat(id || ':' || coalesce(name,'<N>') || ':' || coalesce(qty,'<N>'), '|') FROM (SELECT id, name, qty FROM items ORDER BY id)`
	if hSrc, hDst := sqliteOracleHash(t, srcPath, oracleQ), sqliteOracleHash(t, env.targetFile, oracleQ); hSrc != hDst {
		t.Fatalf("oracle mismatch:\nsrc=%s\ndst=%s", hSrc, hDst)
	}

	// TARGET_TO_SOURCE round trip: add a row on target, sync TargetToSource, re-diff is empty.
	seedSQLite(t, env.targetFile, "INSERT INTO items VALUES (6,'f',60)")
	diffID2, _ := runDataDiff(t, &env)
	res2, cerr2 := applySyncCall(t, env, &pb.ApplySyncRequest{
		DiffId: diffID2, Selections: sel, Direction: pb.SyncDirection_SYNC_DIRECTION_TARGET_TO_SOURCE, Confirmed: true,
	})
	if cerr2 != nil || res2.GetInserted() != 1 {
		t.Fatalf("TargetToSource failed: res=%+v err=%v", res2, cerr2)
	}
	_, afterReverse := runDataDiff(t, &env)
	if afterReverse.GetOnlySource() != 0 || afterReverse.GetOnlyTarget() != 0 || afterReverse.GetChanged() != 0 {
		t.Fatalf("re-diff after TargetToSource not empty: %+v", afterReverse)
	}
}

func TestSyncCycleGeneratedAndIdentity(t *testing.T) {
	ddl := `CREATE TABLE nodes (
		id INTEGER PRIMARY KEY AUTOINCREMENT,
		parent_id INTEGER REFERENCES nodes(id),
		val INTEGER,
		doubled INTEGER GENERATED ALWAYS AS (val * 2) STORED
	)`
	env := compareSetup(t, false,
		[]string{ddl, "INSERT INTO nodes (id, parent_id, val) VALUES (1, 2, 10), (2, 1, 20)"},
		[]string{ddl},
	)
	seedSQLite(t, env.targetFile, "PRAGMA foreign_keys = ON")

	diffID, _ := runDataDiff(t, &env, &pb.TablePair{Source: &pb.TableRef{Table: "nodes"}, Target: &pb.TableRef{Table: "nodes"}})
	sel := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}}}

	scriptResp, err := env.svc.BuildSyncScript(context.Background(), &pb.BuildSyncScriptRequest{DiffId: diffID, Selections: sel})
	if err != nil || scriptResp.GetError() != nil {
		t.Fatalf("BuildSyncScript failed: %v %v", err, scriptResp.GetError())
	}
	if len(scriptResp.GetCounts().GetWarnings()) < 2 {
		t.Fatalf("expected cycle + generated column warnings, got %v", scriptResp.GetCounts().GetWarnings())
	}

	res, cerr := applySyncCall(t, env, &pb.ApplySyncRequest{DiffId: diffID, Selections: sel, Confirmed: true})
	if cerr != nil || res.GetInserted() != 2 {
		t.Fatalf("apply failed: res=%+v err=%v", res, cerr)
	}

	// Inserting a fresh row without id must get id > 2.
	db, err := sql.Open("sqlite", env.targetFile)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = db.Close() }()
	var newID int64
	if err := db.QueryRow("INSERT INTO nodes (parent_id, val) VALUES (1, 30) RETURNING id").Scan(&newID); err != nil {
		t.Fatal(err)
	}
	if newID <= 2 {
		t.Fatalf("expected fresh id > 2 after apply, got %d", newID)
	}
}

func TestSyncConflictOnTargetAndSource(t *testing.T) {
	env := compareSetup(t, false,
		[]string{itemsDDL, "INSERT INTO items VALUES (1,'a',10),(2,'b',20)"},
		[]string{itemsDDL, "INSERT INTO items VALUES (1,'a',99),(2,'b',88)"},
	)
	diffID, _ := runDataDiff(t, &env)
	// Mutate row 1 on target and row 2 on source after diff.
	seedSQLite(t, env.targetFile, "UPDATE items SET qty = 777 WHERE id = 1")
	srcPath := strings.TrimSuffix(env.targetFile, "tgt.db") + "src.db"
	seedSQLite(t, srcPath, "UPDATE items SET qty = 666 WHERE id = 2")

	sel := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_CHANGED}}}
	res, cerr := applySyncCall(t, env, &pb.ApplySyncRequest{DiffId: diffID, Selections: sel, Confirmed: true})
	if cerr != nil {
		t.Fatalf("unexpected error: %v", cerr)
	}
	if res.GetConflicts() != 2 || res.GetUpdated() != 0 || len(res.GetConflictKeys()) != 2 {
		t.Fatalf("expected 2 conflicts, got %+v", res)
	}
}

func TestSyncMidRunFailureAndResume(t *testing.T) {
	env := compareSetup(t, false,
		[]string{itemsDDL, "INSERT INTO items VALUES (1,'a',1),(2,'b',2),(3,'c',3),(4,'d',4)"},
		[]string{
			itemsDDL,
			"CREATE TRIGGER block_four BEFORE INSERT ON items WHEN NEW.id = 4 BEGIN SELECT RAISE(ABORT, 'blocked'); END;",
		},
	)
	diffID, _ := runDataDiff(t, &env)
	sel := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}}}

	// Batch size 2: batch 1 (ids 1,2) commits; batch 2 (ids 3,4) rolls back.
	res1, cerr1 := applySyncCall(t, env, &pb.ApplySyncRequest{DiffId: diffID, Selections: sel, BatchSize: 2, Confirmed: true})
	if cerr1 == nil {
		t.Fatal("expected mid-run error")
	}
	if res1.GetInserted() != 2 {
		t.Fatalf("expected 2 committed from batch 1, got %+v", res1)
	}

	// Remove the blocker and resume with the same diffID; batch 1 must be skipped, batch 2 committed.
	seedSQLite(t, env.targetFile, "DROP TRIGGER block_four")
	res2, cerr2 := applySyncCall(t, env, &pb.ApplySyncRequest{DiffId: diffID, Selections: sel, BatchSize: 2, Confirmed: true})
	if cerr2 != nil {
		t.Fatalf("resume failed: %v", cerr2)
	}
	if res2.GetInserted() != 2 {
		t.Fatalf("expected 2 remaining rows on resume, got %+v", res2)
	}
	_, after := runDataDiff(t, &env)
	if after.GetOnlySource() != 0 || after.GetSame() != 4 {
		t.Fatalf("expected 4 identical rows after resume, got %+v", after)
	}
}

func TestSyncPolicyGuardsAndDryRun(t *testing.T) {
	env := compareSetup(t, true,
		[]string{itemsDDL, "INSERT INTO items VALUES (1,'a',1)"},
		[]string{itemsDDL, "INSERT INTO items VALUES (2,'b',2)"},
	)
	diffID, _ := runDataDiff(t, &env)
	sel := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_UNSPECIFIED}}}

	// Dry run with include_deletes=true succeeds even on production without confirmed, and changes nothing.
	dry, cerr := applySyncCall(t, env, &pb.ApplySyncRequest{DiffId: diffID, Selections: sel, DryRun: true, IncludeDeletes: true})
	if cerr != nil || dry.GetInserted() != 1 || dry.GetDeleted() != 1 {
		t.Fatalf("dry run failed: res=%+v err=%v", dry, cerr)
	}
	_, afterDry := runDataDiff(t, &env)
	if afterDry.GetOnlySource() != 1 || afterDry.GetOnlyTarget() != 1 {
		t.Fatalf("dry run mutated target: %+v", afterDry)
	}

	// Refused when explicitly selecting deletes without include_deletes.
	delOnly := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_TARGET}}}
	_, cerr = applySyncCall(t, env, &pb.ApplySyncRequest{DiffId: diffID, Selections: delOnly, Confirmed: true})
	if cerr.GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED {
		t.Fatalf("expected CONFIRMATION_REQUIRED without include_deletes, got %v", cerr)
	}

	// Wildcard UNSPECIFIED with include_deletes=false skips deletes cleanly.
	_, cerr = applySyncCall(t, env, &pb.ApplySyncRequest{DiffId: diffID, Selections: sel, Confirmed: true})
	if cerr != nil {
		t.Fatalf("expected wildcard with include_deletes=false to succeed, got %v", cerr)
	}

	// Refused without confirmed on production target.
	insOnly := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}}}
	_, cerr = applySyncCall(t, env, &pb.ApplySyncRequest{DiffId: diffID, Selections: insOnly})
	if cerr.GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED {
		t.Fatalf("expected CONFIRMATION_REQUIRED on production target, got %v", cerr)
	}
}

func TestSyncCanaryNoValuesInLogsHistoryOrErrors(t *testing.T) {
	const canary = "CANARY-9f3a71"
	var logs bytes.Buffer
	prev := slog.Default()
	slog.SetDefault(slog.New(slog.NewTextHandler(&logs, &slog.HandlerOptions{Level: slog.LevelDebug})))
	t.Cleanup(func() { slog.SetDefault(prev) })

	env := compareSetup(t, false,
		[]string{itemsDDL, "INSERT INTO items VALUES (1,'" + canary + "',10)"},
		[]string{itemsDDL, "CREATE TRIGGER fail_canary BEFORE INSERT ON items BEGIN SELECT RAISE(ABORT, '" + canary + "'); END;"},
	)
	diffID, _ := runDataDiff(t, &env)
	sel := []*pb.SyncSelection{{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}}}
	_, cerr := applySyncCall(t, env, &pb.ApplySyncRequest{DiffId: diffID, Selections: sel, Confirmed: true})
	if cerr == nil {
		t.Fatal("expected error")
	}
	if strings.Contains(cerr.GetMessage(), canary) || strings.Contains(cerr.GetHint(), canary) {
		t.Fatalf("canary leaked in CompareError: %v", cerr)
	}
	if strings.Contains(logs.String(), canary) {
		t.Fatalf("canary leaked in logs: %s", logs.String())
	}
	entries, _, err := env.history.List(context.Background(), "", "", 20, 0)
	if err != nil {
		t.Fatal(err)
	}
	for _, e := range entries {
		if strings.Contains(e.QueryText, canary) || strings.Contains(e.Error, canary) {
			t.Fatalf("canary leaked in history: %+v", e)
		}
	}
}

func TestSyncMultiTableFKCycleMultiBatch(t *testing.T) {
	ddl := []string{
		`CREATE TABLE alpha (id INTEGER PRIMARY KEY, beta_id INTEGER REFERENCES beta(id))`,
		`CREATE TABLE beta (id INTEGER PRIMARY KEY, alpha_id INTEGER REFERENCES alpha(id))`,
	}
	srcStmts := append(append([]string{}, ddl...),
		`INSERT INTO alpha VALUES (1,10),(2,20),(3,30),(4,40),(5,50),(6,60)`,
		`INSERT INTO beta VALUES (10,1),(20,2),(30,3),(40,4),(50,5),(60,6)`,
	)
	env := compareSetup(t, false, srcStmts, ddl)
	seedSQLite(t, env.targetFile, "PRAGMA foreign_keys = ON")

	pairs := []*pb.TablePair{
		{Source: &pb.TableRef{Table: "alpha"}, Target: &pb.TableRef{Table: "alpha"}},
		{Source: &pb.TableRef{Table: "beta"}, Target: &pb.TableRef{Table: "beta"}},
	}
	diffID, _ := runDataDiff(t, &env, pairs...)
	sels := []*pb.SyncSelection{
		{Pair: 0, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}},
		{Pair: 1, Kinds: []pb.DiffRowKind{pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE}},
	}
	res, cerr := applySyncCall(t, env, &pb.ApplySyncRequest{DiffId: diffID, Selections: sels, BatchSize: 2, Confirmed: true})
	if cerr != nil || res.GetInserted() != 12 {
		t.Fatalf("multi-batch cycle apply failed: res=%+v err=%v", res, cerr)
	}
	_, _ = env.svc.CloseDiff(context.Background(), &pb.CloseDiffRequest{DiffId: diffID})

	diffID2, _ := runDataDiff(t, &env, pairs...)
	page, err := env.svc.ListDiffRows(context.Background(), &pb.ListDiffRowsRequest{DiffId: diffID2, Pair: 0})
	if err != nil || len(page.GetRows()) != 0 {
		t.Fatalf("expected empty re-diff after multi-batch cycle sync, got %v %v", page, err)
	}
}
