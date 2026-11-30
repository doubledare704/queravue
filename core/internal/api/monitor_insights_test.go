package api

import (
	"context"
	"testing"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/session"
)

type fakeInsightConn struct {
	engine.Conn
	sources     []engine.SlowQuerySource
	queries     []engine.SlowQuery
	listErr     error
	topology    engine.Topology
	topologyErr error
	request     engine.SlowQueryRequest
}

func (c *fakeInsightConn) MetricCatalog() []engine.MetricDescriptor { return nil }
func (c *fakeInsightConn) SampleMetrics(context.Context) (engine.MetricSample, error) {
	return engine.MetricSample{}, nil
}

func (c *fakeInsightConn) ListActivity(context.Context, bool) ([]engine.Activity, error) {
	return nil, nil
}

func (c *fakeInsightConn) SlowQuerySources(context.Context) ([]engine.SlowQuerySource, error) {
	return c.sources, nil
}

func (c *fakeInsightConn) ListSlowQueries(_ context.Context, req engine.SlowQueryRequest) ([]engine.SlowQuery, error) {
	c.request = req
	return c.queries, c.listErr
}

func (c *fakeInsightConn) Topology(context.Context) (engine.Topology, error) {
	return c.topology, c.topologyErr
}

func (c *fakeInsightConn) Close() error { return nil }

type insightOpener struct {
	capabilities []engine.Capability
	conn         *fakeInsightConn
}

func (o *insightOpener) Open(context.Context, string) (engine.Conn, engine.Descriptor, error) {
	return o.conn, engine.Descriptor{ID: "fake", Capabilities: o.capabilities}, nil
}

func (o *insightOpener) OpenWithCompanion(ctx context.Context, id string) (engine.Conn, engine.Descriptor, func(), func(context.Context, string) (engine.Conn, error), error) {
	c, desc, err := o.Open(ctx, id)
	return c, desc, nil, func(context.Context, string) (engine.Conn, error) { return o.conn, nil }, err
}

func insightFixture(t *testing.T, capabilities ...engine.Capability) (*MonitorService, string, *fakeInsightConn) {
	t.Helper()
	conn := &fakeInsightConn{}
	sessions := session.NewManager(&insightOpener{capabilities: capabilities, conn: conn})
	t.Cleanup(sessions.Shutdown)
	s, err := sessions.Open(t.Context(), "saved")
	if err != nil {
		t.Fatal(err)
	}
	return NewMonitorService(sessions), s.ID, conn
}

func f64(v float64) *float64 { return &v }
func u64(v uint64) *uint64   { return &v }

func TestInsightRPCsRequireSessionAndCapability(t *testing.T) {
	h, id, _ := insightFixture(t, engine.CapMonitor)
	for _, tc := range []struct {
		id   string
		want codes.Code
	}{{"missing", codes.NotFound}, {id, codes.FailedPrecondition}} {
		if _, err := h.GetSlowQuerySources(t.Context(), &queravuev1.GetSlowQuerySourcesRequest{SessionId: tc.id}); status.Code(err) != tc.want {
			t.Errorf("GetSlowQuerySources(%q) = %v, want %v", tc.id, err, tc.want)
		}
		if _, err := h.ListSlowQueries(t.Context(), &queravuev1.ListSlowQueriesRequest{SessionId: tc.id}); status.Code(err) != tc.want {
			t.Errorf("ListSlowQueries(%q) = %v, want %v", tc.id, err, tc.want)
		}
		if _, err := h.GetTopology(t.Context(), &queravuev1.GetTopologyRequest{SessionId: tc.id}); status.Code(err) != tc.want {
			t.Errorf("GetTopology(%q) = %v, want %v", tc.id, err, tc.want)
		}
	}
}

func TestGetSlowQuerySourcesCarriesReasonAndHint(t *testing.T) {
	h, id, conn := insightFixture(t, engine.CapMonitor, engine.CapSlowQueries)
	conn.sources = []engine.SlowQuerySource{
		{Kind: engine.SlowQueryStatementSummary, Name: "pg_stat_statements", Reason: &monitorutil.UnavailableError{Message: "not installed", Hint: "CREATE EXTENSION pg_stat_statements;"}},
		{Kind: engine.SlowQueryRunning, Name: "Running", Reason: &monitorutil.GrantError{Hint: "pg_read_all_stats"}},
		{Kind: engine.SlowQuerySlowlog, Name: "SLOWLOG", Available: true},
	}
	got, err := h.GetSlowQuerySources(t.Context(), &queravuev1.GetSlowQuerySourcesRequest{SessionId: id})
	if err != nil || len(got.GetSources()) != 3 {
		t.Fatalf("response = %v, %v", got, err)
	}
	unavailable, permission, available := got.Sources[0], got.Sources[1], got.Sources[2]
	if unavailable.Available || unavailable.Reason.Kind != queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_UNAVAILABLE || unavailable.Reason.Hint != "CREATE EXTENSION pg_stat_statements;" {
		t.Fatalf("unavailable = %v", unavailable)
	}
	if permission.Reason.Kind != queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_PERMISSION || permission.Reason.Hint != "pg_read_all_stats" {
		t.Fatalf("permission = %v", permission)
	}
	if !available.Available || available.Reason != nil || available.Kind != queravuev1.SlowQuerySourceKind_SLOW_QUERY_SOURCE_KIND_SLOWLOG {
		t.Fatalf("available = %v", available)
	}
}

func TestListSlowQueriesSortsLimitsAndFilters(t *testing.T) {
	h, id, conn := insightFixture(t, engine.CapMonitor, engine.CapSlowQueries)
	conn.queries = []engine.SlowQuery{
		{Fingerprint: "a", TotalMs: f64(10), MeanMs: f64(5), Calls: u64(2), Database: "one"},
		{Fingerprint: "b", TotalMs: f64(30), MeanMs: f64(1), Calls: u64(30), Database: "one"},
		{Fingerprint: "c", TotalMs: f64(20), MeanMs: f64(9), Calls: u64(1), Database: "two"},
		{Fingerprint: "unset", Database: "one"},
	}
	fingerprints := func(req *queravuev1.ListSlowQueriesRequest) []string {
		req.SessionId = id
		got, err := h.ListSlowQueries(t.Context(), req)
		if err != nil || got.Error != nil {
			t.Fatalf("response = %v, %v", got, err)
		}
		var out []string
		for _, q := range got.Queries {
			out = append(out, q.Fingerprint)
		}
		return out
	}
	assertOrder := func(name string, got []string, want ...string) {
		t.Helper()
		if len(got) != len(want) {
			t.Fatalf("%s = %v, want %v", name, got, want)
		}
		for i := range want {
			if got[i] != want[i] {
				t.Fatalf("%s = %v, want %v", name, got, want)
			}
		}
	}
	assertOrder("default total", fingerprints(&queravuev1.ListSlowQueriesRequest{}), "b", "c", "a", "unset")
	assertOrder("mean", fingerprints(&queravuev1.ListSlowQueriesRequest{Sort: queravuev1.SlowQuerySort_SLOW_QUERY_SORT_MEAN_TIME}), "c", "a", "b", "unset")
	assertOrder("calls limited", fingerprints(&queravuev1.ListSlowQueriesRequest{Sort: queravuev1.SlowQuerySort_SLOW_QUERY_SORT_CALLS, Limit: 2}), "b", "a")
	assertOrder("database", fingerprints(&queravuev1.ListSlowQueriesRequest{Database: "two"}), "c")
	fingerprints(&queravuev1.ListSlowQueriesRequest{Limit: 9000, Sources: []queravuev1.SlowQuerySourceKind{queravuev1.SlowQuerySourceKind_SLOW_QUERY_SOURCE_KIND_SLOWLOG}})
	if conn.request.Limit != 500 || len(conn.request.Sources) != 1 || conn.request.Sources[0] != engine.SlowQuerySlowlog {
		t.Fatalf("engine request = %+v", conn.request)
	}
}

func TestListSlowQueriesReportsErrorsInBand(t *testing.T) {
	h, id, conn := insightFixture(t, engine.CapMonitor, engine.CapSlowQueries)
	conn.listErr = &monitorutil.GrantError{Hint: "pg_read_all_stats"}
	got, err := h.ListSlowQueries(t.Context(), &queravuev1.ListSlowQueriesRequest{SessionId: id})
	if err != nil || got.Error.GetKind() != queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_PERMISSION || got.Error.Hint != "pg_read_all_stats" || len(got.Queries) != 0 {
		t.Fatalf("response = %v, %v", got, err)
	}
}

func TestGetTopologyConvertsMembers(t *testing.T) {
	h, id, conn := insightFixture(t, engine.CapMonitor, engine.CapTopology)
	lag, votes, uptime := 1.5, uint32(1), uint64(60)
	conn.topology = engine.Topology{Kind: engine.TopologyReplicaSet, CurrentMemberID: "a", ReadPreference: "secondaryPreferred",
		Groups: []engine.TopologyGroup{{Name: "rs", Kind: engine.TopologyGroupReplicaSet, Members: []engine.TopologyMember{
			{ID: "a", Address: "a:1", Role: engine.TopologySecondary, State: "SECONDARY", Healthy: true, IsCurrent: true, LagSeconds: &lag, Votes: &votes, UptimeSeconds: &uptime},
			{ID: "b", Role: engine.TopologyArbiter},
		}}}}
	got, err := h.GetTopology(t.Context(), &queravuev1.GetTopologyRequest{SessionId: id})
	if err != nil || got.Error != nil {
		t.Fatalf("response = %v, %v", got, err)
	}
	topology := got.Topology
	member := topology.Groups[0].Members[0]
	if topology.Kind != queravuev1.TopologyKind_TOPOLOGY_KIND_REPLICA_SET || topology.ReadPreference != "secondaryPreferred" || topology.CurrentMemberId != "a" ||
		member.Role != queravuev1.TopologyRole_TOPOLOGY_ROLE_SECONDARY || *member.LagSeconds != 1.5 || *member.Votes != 1 || member.Priority != nil || !member.IsCurrent {
		t.Fatalf("topology = %v", topology)
	}
	if topology.Groups[0].Members[1].Role != queravuev1.TopologyRole_TOPOLOGY_ROLE_ARBITER || topology.Groups[0].Members[1].LagSeconds != nil {
		t.Fatalf("arbiter = %v", topology.Groups[0].Members[1])
	}
	conn.topologyErr = &monitorutil.GrantError{Hint: "clusterMonitor"}
	got, err = h.GetTopology(t.Context(), &queravuev1.GetTopologyRequest{SessionId: id})
	if err != nil || got.Topology != nil || got.Error.GetKind() != queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_PERMISSION {
		t.Fatalf("error response = %v, %v", got, err)
	}
}
