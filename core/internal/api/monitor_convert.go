package api

import (
	"cmp"
	"context"
	"errors"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func metricDescriptors(catalog []engine.MetricDescriptor) []*queravuev1.MetricDescriptor {
	out := make([]*queravuev1.MetricDescriptor, 0, len(catalog))
	for _, d := range catalog {
		//nolint:gosec // MetricUnit, MetricKind and MetricGroup mirror the bounded protobuf enum constants.
		out = append(out, &queravuev1.MetricDescriptor{Key: d.Key, Label: d.Label, Description: d.Description,
			Unit: queravuev1.MetricUnit(d.Unit), Kind: queravuev1.MetricKind(d.Kind), Group: queravuev1.MetricGroup(d.Group)})
	}
	return out
}

func metricSample(catalog []engine.MetricDescriptor, sample engine.MetricSample) *queravuev1.MetricSample {
	out := &queravuev1.MetricSample{UnixMs: sample.At.UnixMilli(), Values: make([]*queravuev1.MetricValue, 0, len(catalog))}
	for _, descriptor := range catalog {
		v := &queravuev1.MetricValue{Key: descriptor.Key}
		if value, ok := sample.Values[descriptor.Key]; ok {
			v.Value = &value
		}
		out.Values = append(out.Values, v)
	}
	return out
}

func activityToProto(a engine.Activity) *queravuev1.Activity {
	out := &queravuev1.Activity{Id: a.ID, User: a.User, Database: a.Database, Client: a.Client,
		State: a.State, Query: a.Query, Wait: a.Wait, Cancellable: a.Cancellable}
	if a.StartedAt != nil {
		started := a.StartedAt.UnixMilli()
		out.StartedUnixMs = &started
	}
	if a.Duration != nil {
		duration := float64(*a.Duration) / float64(time.Millisecond)
		out.DurationMs = &duration
	}
	for _, d := range a.Details {
		out.Details = append(out.Details, &queravuev1.StatEntry{Key: d.Key, Label: d.Label, Value: d.Value})
	}
	return out
}

func toMonitorError(err error) *queravuev1.MonitorError {
	if err == nil {
		return nil
	}
	var grant *monitorutil.GrantError
	var typed *engine.Error
	var message string
	// Driver errors can include row data even after credential redaction.
	if errors.As(err, &typed) && typed.Err == nil {
		message = typed.Msg
	}
	kind := engine.KindOf(err)
	switch {
	case monitorutil.IsNetwork(err):
		return &queravuev1.MonitorError{Kind: queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_NETWORK, Message: "Monitoring connection lost or unreachable"}
	case errors.Is(err, context.Canceled) || kind == engine.KindCanceled:
		return &queravuev1.MonitorError{Kind: queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_CANCELED, Message: "Monitoring operation canceled"}
	case errors.Is(err, context.DeadlineExceeded) || kind == engine.KindTimeout:
		return &queravuev1.MonitorError{Kind: queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_TIMEOUT, Message: "Monitoring operation timed out"}
	case errors.As(err, &grant):
		return &queravuev1.MonitorError{Kind: queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_PERMISSION, Message: grant.Error(), Hint: grant.Hint}
	case kind == engine.KindAuth:
		return &queravuev1.MonitorError{Kind: queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_PERMISSION, Message: "Monitoring access denied"}
	case kind == engine.KindUnsupported:
		return &queravuev1.MonitorError{Kind: queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_UNSUPPORTED, Message: cmp.Or(message, "Monitoring operation is unsupported")}
	case kind == engine.KindNotFound:
		return &queravuev1.MonitorError{Kind: queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_UNAVAILABLE, Message: cmp.Or(message, "Monitoring source or activity is unavailable")}
	default:
		return &queravuev1.MonitorError{Kind: queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_SERVER, Message: cmp.Or(message, "Monitoring operation failed")}
	}
}
