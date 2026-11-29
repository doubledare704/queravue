package api

import (
	"context"
	"errors"
	"fmt"
	"sort"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/monitor"
	"github.com/doubledare704/queravue/core/internal/session"
)

// MonitorService implements queravuev1.MonitorServiceServer.
type MonitorService struct {
	queravuev1.UnimplementedMonitorServiceServer

	sessions *session.Manager
	monitors *monitor.Manager
}

// NewMonitorService shares one monitoring manager across all RPCs.
func NewMonitorService(s *session.Manager) *MonitorService {
	return &MonitorService{sessions: s, monitors: monitor.NewManager(nil)}
}

func (h *MonitorService) lookup(id string) (*session.Session, engine.Monitor, error) {
	s, err := h.sessions.Get(id)
	if err != nil {
		return nil, nil, status.Error(codes.NotFound, "session not found")
	}
	monitorConn, ok := engine.As[engine.Monitor](s.Conn)
	if !ok || !s.Desc.HasCapability(engine.CapMonitor) {
		return nil, nil, status.Error(codes.FailedPrecondition, "session does not support monitoring")
	}
	return s, monitorConn, nil
}

// ListMetrics reads the static catalog without opening a server connection.
func (h *MonitorService) ListMetrics(_ context.Context, req *queravuev1.ListMetricsRequest) (*queravuev1.ListMetricsResponse, error) {
	_, source, err := h.lookup(req.GetSessionId())
	if err != nil {
		return nil, err
	}
	return &queravuev1.ListMetricsResponse{Metrics: metricDescriptors(source.MetricCatalog())}, nil
}

// WatchMetrics sends history before streaming live samples and in-band failures.
func (h *MonitorService) WatchMetrics(req *queravuev1.WatchMetricsRequest, stream queravuev1.MonitorService_WatchMetricsServer) error {
	s, source, err := h.lookup(req.GetSessionId())
	if err != nil {
		return err
	}
	catalog := source.MetricCatalog()
	ctx := stream.Context()
	watch, err := h.monitors.Watch(ctx, s, catalog, time.Duration(req.GetIntervalMs())*time.Millisecond)
	if err != nil {
		if errors.Is(err, session.ErrNotFound) {
			return status.Error(codes.NotFound, "session not found")
		}
		return status.FromContextError(err).Err()
	}
	defer watch.Close()
	backfill := &queravuev1.MetricBackfill{Metrics: metricDescriptors(catalog),
		IntervalMs: uint32(watch.Interval / time.Millisecond)} //nolint:gosec // the maximum interval comes from the uint32 request
	for _, s := range watch.Backfill {
		backfill.Samples = append(backfill.Samples, metricSample(catalog, s))
	}
	if err := stream.Send(&queravuev1.WatchMetricsResponse{Event: &queravuev1.WatchMetricsResponse_Backfill{Backfill: backfill}}); err != nil {
		return fmt.Errorf("send monitoring backfill: %w", err)
	}
	for {
		select {
		case <-ctx.Done():
			return status.FromContextError(ctx.Err()).Err()
		case event, ok := <-watch.Events:
			if !ok {
				return nil
			}
			response := &queravuev1.WatchMetricsResponse{}
			if event.Err != nil {
				response.Event = &queravuev1.WatchMetricsResponse_Error{Error: toMonitorError(event.Err)}
			} else {
				response.Event = &queravuev1.WatchMetricsResponse_Sample{Sample: metricSample(catalog, *event.Sample)}
			}
			if err := stream.Send(response); err != nil {
				return fmt.Errorf("send monitoring event: %w", err)
			}
		}
	}
}

// ListActivity reports visible activity even when a grant limits the list.
func (h *MonitorService) ListActivity(ctx context.Context, req *queravuev1.ListActivityRequest) (*queravuev1.ListActivityResponse, error) {
	s, _, err := h.lookup(req.GetSessionId())
	if err != nil {
		return nil, err
	}
	var activities []engine.Activity
	err = h.monitors.WithMonitor(ctx, s, func(ctx context.Context, _ engine.Conn, source engine.Monitor) error {
		var err error
		activities, err = source.ListActivity(ctx, req.GetIncludeIdle())
		return err
	})
	if errors.Is(err, session.ErrNotFound) {
		return nil, status.Error(codes.NotFound, "session not found")
	}
	sort.SliceStable(activities, func(i, j int) bool {
		return activityDuration(activities[i].Duration) > activityDuration(activities[j].Duration)
	})
	out := &queravuev1.ListActivityResponse{Error: toMonitorError(err)}
	for _, activity := range activities {
		if activity.Client != monitorutil.ApplicationName {
			out.Activities = append(out.Activities, activityToProto(activity))
		}
	}
	return out, nil
}

// CancelActivity requires confirmation on every connection.
func (h *MonitorService) CancelActivity(ctx context.Context, req *queravuev1.CancelActivityRequest) (*queravuev1.CancelActivityResponse, error) {
	s, _, err := h.lookup(req.GetSessionId())
	if err != nil {
		return nil, err
	}
	if _, ok := engine.As[engine.ActivityKiller](s.Conn); !ok {
		return &queravuev1.CancelActivityResponse{Error: toMonitorError(activityCancelUnsupported(s.Desc.ID))}, nil
	}
	if !req.GetConfirmed() {
		action := "cancel activity"
		if req.GetTerminate() {
			action = "terminate activity"
		}
		operation := fmt.Sprintf("%s %q", action, req.GetActivityId())
		return &queravuev1.CancelActivityResponse{Error: &queravuev1.MonitorError{
			Kind:    queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_CONFIRMATION_REQUIRED,
			Message: "Stopping activity requires confirmation", Operation: operation,
		}}, nil
	}
	err = h.monitors.WithMonitor(ctx, s, func(ctx context.Context, conn engine.Conn, _ engine.Monitor) error {
		killer, ok := engine.As[engine.ActivityKiller](conn)
		if !ok {
			return activityCancelUnsupported(s.Desc.ID)
		}
		return killer.CancelActivity(ctx, req.GetActivityId(), req.GetTerminate())
	})
	if errors.Is(err, session.ErrNotFound) {
		return nil, status.Error(codes.NotFound, "session not found")
	}
	return &queravuev1.CancelActivityResponse{Error: toMonitorError(err)}, nil
}

func activityCancelUnsupported(engineID string) error {
	return engine.Errorf(engine.KindUnsupported, engineID, "cancel activity", "canceling activity is unavailable")
}

func activityDuration(d *time.Duration) time.Duration {
	if d == nil {
		return -1
	}
	return *d
}
