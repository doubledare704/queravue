package api_test

import (
	"bytes"
	"context"
	"log/slog"
	"path/filepath"
	"strings"
	"testing"

	"google.golang.org/grpc"

	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

type dataStream struct {
	grpc.ServerStream
	events []*pb.StartDataDiffResponse
}

func (s *dataStream) Context() context.Context { return context.Background() }
func (s *dataStream) Send(e *pb.StartDataDiffResponse) error {
	s.events = append(s.events, e)
	return nil
}

const itemsDDL = "CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT, qty INTEGER)"

func (e compareEnv) startData(t *testing.T) *dataStream {
	t.Helper()
	e.svc.SetStateDir(e.stateDir)
	stream := &dataStream{}
	table := &pb.TableRef{Table: "items"}
	req := &pb.StartDataDiffRequest{
		Source: &pb.CompareSide{ConnectionId: "src"}, Target: &pb.CompareSide{ConnectionId: e.target},
		Pairs: []*pb.TablePair{{Source: table, Target: table}},
	}
	if err := e.svc.StartDataDiff(req, stream); err != nil {
		t.Fatal(err)
	}
	return stream
}

func TestDataDiffCountsListRowsAndCloseRemovesFile(t *testing.T) {
	env := compareSetup(t, true,
		[]string{itemsDDL, "INSERT INTO items VALUES (1,'a',1),(2,'b',2),(3,'c',3),(4,'d',4)"},
		[]string{itemsDDL, "INSERT INTO items VALUES (1,'a',1),(2,'b',9),(4,'d',4),(5,'e',5)"})
	stream := env.startData(t)
	var counts *pb.PairCounts
	var diffID string
	for _, ev := range stream.events {
		switch {
		case ev.GetError() != nil:
			t.Fatalf("diff failed: %v", ev.GetError())
		case ev.GetPairDone() != nil:
			counts = ev.GetPairDone()
		case ev.GetDone() != nil:
			diffID = ev.GetDone().GetDiffId()
		}
	}
	if counts.GetOnlySource() != 1 || counts.GetOnlyTarget() != 1 || counts.GetChanged() != 1 || counts.GetSame() != 2 {
		t.Fatalf("counts %v", counts)
	}
	ctx := context.Background()
	page, err := env.svc.ListDiffRows(ctx, &pb.ListDiffRowsRequest{DiffId: diffID, PageSize: 2})
	if err != nil || page.GetError() != nil || len(page.GetRows()) != 2 || page.GetNextPageToken() == "" {
		t.Fatalf("first page %v %v", page, err)
	}
	rest, _ := env.svc.ListDiffRows(ctx, &pb.ListDiffRowsRequest{DiffId: diffID, PageSize: 2, PageToken: page.GetNextPageToken()})
	if len(rest.GetRows()) != 1 || rest.GetNextPageToken() != "" {
		t.Fatalf("second page %v", rest)
	}
	changed, _ := env.svc.ListDiffRows(ctx, &pb.ListDiffRowsRequest{DiffId: diffID, Kind: pb.DiffRowKind_DIFF_ROW_KIND_CHANGED})
	if len(changed.GetRows()) != 1 || changed.GetRows()[0].GetKey().GetValues()[0] != "2" {
		t.Fatalf("changed rows %v", changed)
	}
	found, _ := env.svc.ListDiffRows(ctx, &pb.ListDiffRowsRequest{DiffId: diffID, KeyFilter: &pb.KeyValues{Values: []string{"3"}}})
	if len(found.GetRows()) != 1 || found.GetRows()[0].GetKind() != pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE {
		t.Fatalf("key filter %v", found)
	}
	pairs, err := env.svc.GetRowPairs(ctx, &pb.GetRowPairsRequest{DiffId: diffID, Keys: []*pb.KeyValues{{Values: []string{"2"}}, {Values: []string{"3"}}}})
	if err != nil || pairs.GetError() != nil || len(pairs.GetPairs()) != 2 {
		t.Fatalf("row pairs %v %v", pairs, err)
	}
	both, onlySource := pairs.GetPairs()[0], pairs.GetPairs()[1]
	if len(both.GetSource().GetDifferingColumns()) != 1 || both.GetSource().GetDifferingColumns()[0] != "qty" || both.GetTarget().GetValues()[2] != "9" {
		t.Fatalf("changed pair %v", both)
	}
	if !onlySource.GetSource().GetPresent() || onlySource.GetTarget().GetPresent() {
		t.Fatalf("only-source pair %v", onlySource)
	}
	if files, _ := filepath.Glob(filepath.Join(env.stateDir, "data-diff", "*")); len(files) != 1 {
		t.Fatalf("want one spill file while the diff is open, have %v", files)
	}
	if _, err := env.svc.CloseDiff(ctx, &pb.CloseDiffRequest{DiffId: diffID}); err != nil {
		t.Fatal(err)
	}
	if files, _ := filepath.Glob(filepath.Join(env.stateDir, "data-diff", "*")); len(files) != 0 {
		t.Fatalf("spill files left after close: %v", files)
	}
}

func TestDataDiffRefusesUnmappedColumns(t *testing.T) {
	env := compareSetup(t, false,
		[]string{itemsDDL},
		[]string{"CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT, qty INTEGER, extra TEXT)"})
	stream := env.startData(t)
	last := stream.events[len(stream.events)-1].GetError()
	if last.GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_UNMAPPED_COLUMNS {
		t.Fatalf("want UNMAPPED_COLUMNS, got %v", last)
	}
	if files, _ := filepath.Glob(filepath.Join(env.stateDir, "data-diff", "*")); len(files) != 0 {
		t.Fatalf("refused run left files %v", files)
	}
}

func TestDataDiffKeepsRowValuesOutOfLogsErrorsAndHistory(t *testing.T) {
	const canary = "CANARY-5d1e88"
	var logs bytes.Buffer
	previous := slog.Default()
	slog.SetDefault(slog.New(slog.NewTextHandler(&logs, &slog.HandlerOptions{Level: slog.LevelDebug})))
	t.Cleanup(func() { slog.SetDefault(previous) })
	env := compareSetup(t, true,
		[]string{itemsDDL, "INSERT INTO items VALUES (1,'a','" + canary + "')"},
		[]string{itemsDDL, "INSERT INTO items VALUES (1,'a',1)"})
	stream := env.startData(t)
	failure := stream.events[len(stream.events)-1].GetError()
	if failure == nil {
		t.Fatal("expected the unencodable value to fail the run")
	}
	entries, _, err := env.history.List(context.Background(), "", "", 50, 0)
	if err != nil {
		t.Fatal(err)
	}
	var seen strings.Builder
	seen.WriteString(failure.String() + logs.String())
	for _, entry := range entries {
		seen.WriteString(entry.QueryText + entry.Error)
	}
	if strings.Contains(seen.String(), canary) {
		t.Fatalf("a row value reached an error, log or history entry: %s", seen.String())
	}
	if files, _ := filepath.Glob(filepath.Join(env.stateDir, "data-diff", "*")); len(files) != 0 {
		t.Fatalf("failed run left files %v", files)
	}
}

func spillFiles(env compareEnv) []string {
	files, _ := filepath.Glob(filepath.Join(env.stateDir, "data-diff", "*"))
	return files
}

func TestDataDiffShutdownClosesOpenDiffs(t *testing.T) {
	env := compareSetup(t, false, []string{itemsDDL}, []string{itemsDDL})
	env.startData(t)
	if len(spillFiles(env)) != 1 || env.sessions.Len() != 2 {
		t.Fatalf("open diff should keep a file and two sessions, have %v and %d", spillFiles(env), env.sessions.Len())
	}
	env.svc.Shutdown()
	if len(spillFiles(env)) != 0 || env.sessions.Len() != 0 {
		t.Fatalf("shutdown left %v and %d sessions", spillFiles(env), env.sessions.Len())
	}
}

func TestDataDiffClosesSourceSessionWhenTargetCannotOpen(t *testing.T) {
	env := compareSetup(t, false, []string{itemsDDL}, []string{itemsDDL})
	env.target = "missing"
	stream := env.startData(t)
	if stream.events[len(stream.events)-1].GetError() == nil || env.sessions.Len() != 0 {
		t.Fatalf("want an error and no open sessions, have %d", env.sessions.Len())
	}
}

func TestDataDiffRefusesBadRequests(t *testing.T) {
	env := compareSetup(t, false, []string{itemsDDL}, []string{itemsDDL})
	stream := &dataStream{}
	req := &pb.StartDataDiffRequest{
		Source: &pb.CompareSide{ConnectionId: "src"}, Target: &pb.CompareSide{ConnectionId: "tgt"},
		Pairs: []*pb.TablePair{{Source: &pb.TableRef{Table: "items"}}},
	}
	env.svc.SetStateDir(env.stateDir)
	if err := env.svc.StartDataDiff(req, stream); err != nil || stream.events[0].GetError().GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID {
		t.Fatalf("missing target table: %v %v", stream.events, err)
	}
	req.Pairs[0].Target = &pb.TableRef{Table: "items"}
	env.svc.SetStateDir("")
	stream = &dataStream{}
	if err := env.svc.StartDataDiff(req, stream); err != nil || stream.events[0].GetError().GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED {
		t.Fatalf("empty state dir: %v %v", stream.events, err)
	}
}

func TestDataDiffNamesDifferingColumnsPerSide(t *testing.T) {
	env := compareSetup(t, false,
		[]string{itemsDDL, "INSERT INTO items VALUES (1,'a',1)"},
		[]string{"CREATE TABLE items (id INTEGER PRIMARY KEY, name TEXT, amount INTEGER)", "INSERT INTO items VALUES (1,'a',2)"})
	env.svc.SetStateDir(env.stateDir)
	stream := &dataStream{}
	table := &pb.TableRef{Table: "items"}
	req := &pb.StartDataDiffRequest{
		Source: &pb.CompareSide{ConnectionId: "src"}, Target: &pb.CompareSide{ConnectionId: "tgt"},
		Pairs: []*pb.TablePair{{Source: table, Target: table, ColumnMap: map[string]string{"qty": "amount"}}},
	}
	if err := env.svc.StartDataDiff(req, stream); err != nil {
		t.Fatal(err)
	}
	var diffID string
	for _, ev := range stream.events {
		if ev.GetError() != nil {
			t.Fatalf("diff failed: %v", ev.GetError())
		}
		if ev.GetDone() != nil {
			diffID = ev.GetDone().GetDiffId()
		}
	}
	pairs, err := env.svc.GetRowPairs(context.Background(), &pb.GetRowPairsRequest{DiffId: diffID, Keys: []*pb.KeyValues{{Values: []string{"1"}}}})
	if err != nil || pairs.GetError() != nil {
		t.Fatalf("%v %v", pairs, err)
	}
	row := pairs.GetPairs()[0]
	if row.GetSource().GetDifferingColumns()[0] != "qty" || row.GetTarget().GetDifferingColumns()[0] != "amount" {
		t.Fatalf("differing columns %v / %v", row.GetSource().GetDifferingColumns(), row.GetTarget().GetDifferingColumns())
	}
}
