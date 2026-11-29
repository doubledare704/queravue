package api

import (
	"context"
	"errors"
	"testing"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/session"
)

type fakeMonitorConn struct {
	engine.Conn
	sampleErr     error
	activityErr   error
	cancelID      string
	terminate     bool
	includeIdle   bool
	sampleCount   int
	activityCount int
	closeCount    int
}

func (*fakeMonitorConn) MetricCatalog() []engine.MetricDescriptor {
	return []engine.MetricDescriptor{
		monitorutil.Gauge("gauge", "Gauge", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Counter("counter", "Counter", engine.MetricGroupThroughput),
	}
}

func (c *fakeMonitorConn) SampleMetrics(context.Context) (engine.MetricSample, error) {
	c.sampleCount++
	return engine.MetricSample{Values: map[string]float64{"gauge": 0, "counter": 100}}, c.sampleErr
}

func (c *fakeMonitorConn) ListActivity(_ context.Context, includeIdle bool) ([]engine.Activity, error) {
	c.includeIdle = includeIdle
	c.activityCount++
	shorter, longer := time.Second, 2*time.Second
	started := time.Unix(100, 0)
	return []engine.Activity{
		{ID: "1", Client: monitorutil.ApplicationName},
		{ID: "2", Duration: &shorter},
		{ID: "3", Duration: &longer, StartedAt: &started, Query: "SELECT 3"},
	}, c.activityErr
}

func (c *fakeMonitorConn) CancelActivity(_ context.Context, id string, terminate bool) error {
	c.cancelID, c.terminate = id, terminate
	return nil
}

func (c *fakeMonitorConn) Close() error { c.closeCount++; return nil }

type monitorOpener struct {
	capable            bool
	companionErr       error
	primary, dedicated *fakeMonitorConn
}

func (o *monitorOpener) Open(context.Context, string) (engine.Conn, engine.Descriptor, error) {
	desc := engine.Descriptor{ID: "fake"}
	if o.capable {
		desc.Capabilities = append(desc.Capabilities, engine.CapMonitor)
	}
	return o.primary, desc, nil
}

func (o *monitorOpener) OpenWithCompanion(ctx context.Context, id string) (engine.Conn, engine.Descriptor, func(), func(context.Context, string) (engine.Conn, error), error) {
	c, desc, err := o.Open(ctx, id)
	return c, desc, nil, func(_ context.Context, app string) (engine.Conn, error) {
		if app != monitorutil.ApplicationName {
			return nil, errors.New("missing application name")
		}
		return o.dedicated, o.companionErr
	}, err
}

func monitorFixture(t *testing.T, capable bool) (*MonitorService, string, *monitorOpener) {
	t.Helper()
	opener := &monitorOpener{capable: capable, primary: &fakeMonitorConn{}, dedicated: &fakeMonitorConn{}}
	sessions := session.NewManager(opener)
	t.Cleanup(sessions.Shutdown)
	s, err := sessions.Open(t.Context(), "saved")
	if err != nil {
		t.Fatal(err)
	}
	return NewMonitorService(sessions), s.ID, opener
}

func TestMonitorCatalogAndRequestPreconditions(t *testing.T) {
	h, id, _ := monitorFixture(t, false)
	for _, tc := range []struct {
		id   string
		want codes.Code
	}{{"missing", codes.NotFound}, {id, codes.FailedPrecondition}} {
		if _, err := h.ListMetrics(t.Context(), &queravuev1.ListMetricsRequest{SessionId: tc.id}); status.Code(err) != tc.want {
			t.Fatalf("ListMetrics(%q) = %v, want %v", tc.id, err, tc.want)
		}
		if _, err := h.ListActivity(t.Context(), &queravuev1.ListActivityRequest{SessionId: tc.id}); status.Code(err) != tc.want {
			t.Fatalf("ListActivity(%q) = %v, want %v", tc.id, err, tc.want)
		}
		if _, err := h.CancelActivity(t.Context(), &queravuev1.CancelActivityRequest{SessionId: tc.id}); status.Code(err) != tc.want {
			t.Fatalf("CancelActivity(%q) = %v, want %v", tc.id, err, tc.want)
		}
		if err := h.WatchMetrics(&queravuev1.WatchMetricsRequest{SessionId: tc.id}, nil); status.Code(err) != tc.want {
			t.Fatalf("WatchMetrics(%q) = %v, want %v", tc.id, err, tc.want)
		}
	}
	h, id, _ = monitorFixture(t, true)
	response, err := h.ListMetrics(t.Context(), &queravuev1.ListMetricsRequest{SessionId: id})
	if err != nil || len(response.GetMetrics()) != 2 || response.GetMetrics()[1].GetKey() != "counter" ||
		response.GetMetrics()[1].GetKind() != queravuev1.MetricKind_METRIC_KIND_COUNTER {
		t.Fatalf("catalog = %v, %v", response, err)
	}
}

func TestMonitorActivityFiltersSortsAndRequiresConfirmation(t *testing.T) {
	h, id, opener := monitorFixture(t, true)
	opener.dedicated.activityErr = &monitorutil.GrantError{Hint: "PROCESS"}
	list, err := h.ListActivity(t.Context(), &queravuev1.ListActivityRequest{SessionId: id, IncludeIdle: true})
	if err != nil || list.GetError().GetKind() != queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_PERMISSION ||
		list.GetError().GetHint() != "PROCESS" || len(list.GetActivities()) != 2 {
		t.Fatalf("activity = %v, %v", list, err)
	}
	first := list.GetActivities()[0]
	if first.GetId() != "3" || first.GetQuery() != "SELECT 3" || first.GetDurationMs() != 2000 || first.GetStartedUnixMs() != 100000 ||
		!opener.dedicated.includeIdle || opener.primary.activityCount != 0 {
		t.Fatalf("first activity = %v", first)
	}

	cancel := &queravuev1.CancelActivityRequest{SessionId: id, ActivityId: "3", Terminate: true}
	refused, err := h.CancelActivity(t.Context(), cancel)
	if err != nil || refused.GetError().GetKind() != queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_CONFIRMATION_REQUIRED ||
		refused.GetError().GetOperation() != `terminate activity "3"` || opener.dedicated.cancelID != "" {
		t.Fatalf("unconfirmed cancel = %v, %v", refused, err)
	}
	cancel.Confirmed = true
	stopped, err := h.CancelActivity(t.Context(), cancel)
	if err != nil || stopped.GetError() != nil || opener.dedicated.cancelID != "3" || !opener.dedicated.terminate ||
		opener.primary.cancelID != "" {
		t.Fatalf("confirmed cancel = %v, %v", stopped, err)
	}
}

type monitorTestStream struct {
	grpc.ServerStream
	ctx    context.Context
	events []*queravuev1.WatchMetricsResponse
	limit  int
}

var errWatchTestComplete = errors.New("watch test complete")

func (s *monitorTestStream) Context() context.Context { return s.ctx }

func (s *monitorTestStream) Send(event *queravuev1.WatchMetricsResponse) error {
	s.events = append(s.events, event)
	if len(s.events) == s.limit {
		return errWatchTestComplete
	}
	return nil
}

func TestMonitorWatchBackfillThenSamplesOrNetworkFailure(t *testing.T) {
	for _, network := range []bool{false, true} {
		h, id, opener := monitorFixture(t, true)
		stream := &monitorTestStream{ctx: t.Context(), limit: 2}
		if network {
			stream.limit = 0
			opener.dedicated.sampleErr = engine.Errorf(engine.KindNetwork, "fake", "sample", "private driver detail")
		}
		err := h.WatchMetrics(&queravuev1.WatchMetricsRequest{SessionId: id, IntervalMs: 200}, stream)
		if network && err != nil || !network && !errors.Is(err, errWatchTestComplete) {
			t.Fatalf("network=%t watch result = %v", network, err)
		}
		if len(stream.events) != 2 || stream.events[0].GetBackfill().GetIntervalMs() != 1000 ||
			len(stream.events[0].GetBackfill().GetSamples()) != 0 || opener.primary.sampleCount != 0 || opener.dedicated.closeCount != 1 {
			t.Fatalf("watch events = %v", stream.events)
		}
		if network {
			reported := stream.events[1].GetError()
			if reported.GetKind() != queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_NETWORK || reported.GetMessage() == "private driver detail" {
				t.Fatalf("network event = %v", reported)
			}
		} else {
			values := stream.events[1].GetSample().GetValues()
			if len(values) != 2 || values[0].Value == nil || values[0].GetValue() != 0 || values[1].Value != nil {
				t.Fatalf("first sample values = %v", values)
			}
		}
	}
}

type readOnlyMonitorConn struct {
	engine.Conn
	engine.Monitor
}

func TestMonitorCancellationUnsupportedBeforeConfirmation(t *testing.T) {
	h, id, opener := monitorFixture(t, true)
	s, err := h.sessions.Get(id)
	if err != nil {
		t.Fatal(err)
	}
	s.Conn = readOnlyMonitorConn{Conn: opener.primary, Monitor: opener.primary}
	response, err := h.CancelActivity(t.Context(), &queravuev1.CancelActivityRequest{SessionId: id, ActivityId: "3"})
	if err != nil || response.GetError().GetKind() != queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_UNSUPPORTED ||
		opener.dedicated.closeCount != 0 {
		t.Fatalf("monitor without cancellation support = %v, %v", response, err)
	}
}

func TestMonitorUnaryRequestsReturnNotFoundWhenCompanionCannotAttach(t *testing.T) {
	h, id, opener := monitorFixture(t, true)
	opener.companionErr = session.ErrNotFound
	_, err := h.ListActivity(t.Context(), &queravuev1.ListActivityRequest{SessionId: id})
	if status.Code(err) != codes.NotFound {
		t.Fatalf("activity = %v, want NOT_FOUND", err)
	}
	_, err = h.CancelActivity(t.Context(), &queravuev1.CancelActivityRequest{SessionId: id, Confirmed: true})
	if status.Code(err) != codes.NotFound {
		t.Fatalf("cancel = %v, want NOT_FOUND", err)
	}
}

func TestMonitorErrorIncludesSafeDetail(t *testing.T) {
	for _, tc := range []struct {
		err  error
		kind queravuev1.MonitorErrorKind
		want string
	}{
		{engine.Errorf(engine.KindUnsupported, "test", "cancel", "Termination required"), queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_UNSUPPORTED, "Termination required"},
		{engine.Errorf(engine.KindNotFound, "test", "cancel", "Session ended"), queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_UNAVAILABLE, "Session ended"},
		{engine.Errorf(engine.KindServer, "test", "sample", "Monitoring driver failed"), queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_SERVER, "Monitoring driver failed"},
		{&engine.Error{Kind: engine.KindServer, Msg: "Sensitive row", Err: errors.New("driver error")}, queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_SERVER, "Monitoring operation failed"},
	} {
		got := toMonitorError(tc.err)
		if got.GetKind() != tc.kind || got.GetMessage() != tc.want {
			t.Errorf("monitor error = %v, want %s %q", got, tc.kind, tc.want)
		}
	}
}
