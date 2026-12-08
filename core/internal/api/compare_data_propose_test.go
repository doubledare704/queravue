package api_test

import (
	"context"
	"net"
	"strings"
	"testing"

	"google.golang.org/grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/status"
	"google.golang.org/grpc/test/bufconn"
	"google.golang.org/protobuf/types/known/emptypb"

	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func (e compareEnv) propose(t *testing.T) *pb.ProposeTablePairsResponse {
	t.Helper()
	resp, err := e.svc.ProposeTablePairs(context.Background(), &pb.ProposeTablePairsRequest{
		Source: &pb.CompareSide{ConnectionId: "src"}, Target: &pb.CompareSide{ConnectionId: e.target},
	})
	if err != nil {
		t.Fatal(err)
	}
	if resp.GetError() != nil {
		t.Fatalf("propose failed: %v", resp.GetError())
	}
	return resp
}

func TestProposeTablePairsMatchesTablesPicksKeysAndRefusesTheRest(t *testing.T) {
	env := compareSetup(t, false,
		[]string{
			itemsDDL,
			"CREATE TABLE Orders (Id INTEGER PRIMARY KEY, Name TEXT)",
			"CREATE TABLE notes (body TEXT)",
			"CREATE TABLE only_source (id INTEGER PRIMARY KEY)",
		},
		[]string{
			itemsDDL,
			"CREATE TABLE orders (id INTEGER PRIMARY KEY, name TEXT)",
			"CREATE TABLE notes (body TEXT)",
			"CREATE TABLE only_target (id INTEGER PRIMARY KEY)",
		})
	resp := env.propose(t)
	pairs := map[string]*pb.TablePair{}
	for _, pair := range resp.GetPairs() {
		pairs[pair.GetSource().GetTable()] = pair
	}
	if len(pairs) != 2 || pairs["items"] == nil || pairs["Orders"] == nil {
		t.Fatalf("pairs = %v, want items and Orders", resp.GetPairs())
	}
	if got := pairs["items"].GetKeyColumns(); len(got) != 1 || got[0] != "id" {
		t.Errorf("items key = %v, want [id]", got)
	}
	orders := pairs["Orders"]
	if orders.GetTarget().GetTable() != "orders" || orders.GetColumnMap()["Id"] != "id" || orders.GetColumnMap()["Name"] != "name" {
		t.Errorf("Orders pair = %v, want target orders with case-only column map", orders)
	}
	if len(resp.GetRefused()) != 1 {
		t.Fatalf("refused = %v, want only notes", resp.GetRefused())
	}
	refusal := resp.GetRefused()[0]
	if refusal.GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_KEY_MISSING || !strings.HasPrefix(refusal.GetMessage(), "notes: ") || strings.Contains(refusal.GetMessage(), "KEY_MISSING") {
		t.Errorf("refusal = %v, want KEY_MISSING naming notes without repeating the kind", refusal)
	}
}

func TestProposedPairsAreAcceptedByStartDataDiff(t *testing.T) {
	env := compareSetup(t, false,
		[]string{"CREATE TABLE Orders (Id INTEGER PRIMARY KEY, Name TEXT)", "INSERT INTO Orders VALUES (1,'a'),(2,'b')"},
		[]string{"CREATE TABLE orders (id INTEGER PRIMARY KEY, name TEXT)", "INSERT INTO orders VALUES (1,'a'),(2,'x'),(3,'c')"})
	resp := env.propose(t)
	env.svc.SetStateDir(env.stateDir)
	stream := &dataStream{}
	req := &pb.StartDataDiffRequest{
		Source: &pb.CompareSide{ConnectionId: "src"}, Target: &pb.CompareSide{ConnectionId: env.target},
		Pairs: resp.GetPairs(),
	}
	if err := env.svc.StartDataDiff(req, stream); err != nil {
		t.Fatal(err)
	}
	var counts *pb.PairCounts
	for _, ev := range stream.events {
		if ev.GetError() != nil {
			t.Fatalf("StartDataDiff refused a proposed pair: %v", ev.GetError())
		}
		if ev.GetPairDone() != nil {
			counts = ev.GetPairDone()
		}
	}
	if counts == nil || counts.GetOnlyTarget() != 1 || counts.GetChanged() != 1 || counts.GetSame() != 1 {
		t.Errorf("counts = %v, want 1 only-target, 1 changed, 1 same", counts)
	}
}

func TestProposeTablePairsNeedsConnections(t *testing.T) {
	env := compareSetup(t, false, []string{itemsDDL}, []string{itemsDDL})
	resp, err := env.svc.ProposeTablePairs(context.Background(), &pb.ProposeTablePairsRequest{})
	if err != nil || resp.GetError().GetKind() != pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID {
		t.Errorf("resp = %v, err = %v, want an INVALID in-band error", resp, err)
	}
}

func TestEveryCompareRPCIsImplemented(t *testing.T) {
	env := compareSetup(t, false, []string{itemsDDL}, []string{itemsDDL})
	listener := bufconn.Listen(1 << 20)
	server := grpc.NewServer()
	pb.RegisterCompareServiceServer(server, env.svc)
	go func() { _ = server.Serve(listener) }()
	t.Cleanup(server.Stop)
	conn, err := grpc.NewClient("passthrough:///bufnet",
		grpc.WithContextDialer(func(ctx context.Context, _ string) (net.Conn, error) { return listener.DialContext(ctx) }),
		grpc.WithTransportCredentials(insecure.NewCredentials()))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = conn.Close() })
	// An empty message is the wire form of a request with every field unset.
	ctx := context.Background()
	desc := pb.CompareService_ServiceDesc
	for _, method := range desc.Methods {
		err := conn.Invoke(ctx, "/"+desc.ServiceName+"/"+method.MethodName, &emptypb.Empty{}, &emptypb.Empty{})
		if status.Code(err) == codes.Unimplemented {
			t.Errorf("%s is declared in the proto but not implemented", method.MethodName)
		}
	}
	for _, stream := range desc.Streams {
		cs, err := conn.NewStream(ctx, &grpc.StreamDesc{ServerStreams: true}, "/"+desc.ServiceName+"/"+stream.StreamName)
		if err == nil {
			_ = cs.SendMsg(&emptypb.Empty{})
			_ = cs.CloseSend()
			err = cs.RecvMsg(&emptypb.Empty{})
		}
		if status.Code(err) == codes.Unimplemented {
			t.Errorf("%s is declared in the proto but not implemented", stream.StreamName)
		}
	}
}
