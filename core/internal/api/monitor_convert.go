package api

import (
	"cmp"
	"context"
	"errors"
	"slices"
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
	var unavailable *monitorutil.UnavailableError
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
	case errors.As(err, &unavailable):
		return &queravuev1.MonitorError{Kind: queravuev1.MonitorErrorKind_MONITOR_ERROR_KIND_UNAVAILABLE, Message: unavailable.Message, Hint: unavailable.Hint}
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

const (
	defaultSlowQueryLimit = 50
	maxSlowQueryLimit     = 500
)

func slowQueryRequest(req *queravuev1.ListSlowQueriesRequest) engine.SlowQueryRequest {
	out := engine.SlowQueryRequest{Sort: engine.SlowQueryByTotalTime, Limit: defaultSlowQueryLimit, Database: req.GetDatabase()}
	switch req.GetSort() {
	case queravuev1.SlowQuerySort_SLOW_QUERY_SORT_MEAN_TIME:
		out.Sort = engine.SlowQueryByMeanTime
	case queravuev1.SlowQuerySort_SLOW_QUERY_SORT_CALLS:
		out.Sort = engine.SlowQueryByCalls
	}
	if n := int(req.GetLimit()); n > 0 {
		out.Limit = min(n, maxSlowQueryLimit)
	}
	for _, kind := range req.GetSources() {
		out.Sources = append(out.Sources, engine.SlowQuerySourceKind(kind))
	}
	return out
}

func slowQuerySortKey(q engine.SlowQuery, sort engine.SlowQuerySort) float64 {
	var value *float64
	switch sort {
	case engine.SlowQueryByMeanTime:
		value = q.MeanMs
	case engine.SlowQueryByCalls:
		if q.Calls != nil {
			calls := float64(*q.Calls)
			value = &calls
		}
	default:
		value = q.TotalMs
	}
	if value == nil {
		return -1
	}
	return *value
}

func selectSlowQueries(queries []engine.SlowQuery, req engine.SlowQueryRequest) []engine.SlowQuery {
	kept := make([]engine.SlowQuery, 0, len(queries))
	for _, q := range queries {
		if req.Database == "" || q.Database == "" || q.Database == req.Database {
			kept = append(kept, q)
		}
	}
	slices.SortStableFunc(kept, func(a, b engine.SlowQuery) int {
		return cmp.Compare(slowQuerySortKey(b, req.Sort), slowQuerySortKey(a, req.Sort))
	})
	if len(kept) > req.Limit {
		kept = kept[:req.Limit]
	}
	return kept
}

func statEntries(details []engine.StatEntry) []*queravuev1.StatEntry {
	var out []*queravuev1.StatEntry
	for _, d := range details {
		out = append(out, &queravuev1.StatEntry{Key: d.Key, Label: d.Label, Value: d.Value})
	}
	return out
}

func slowQuerySourceToProto(s engine.SlowQuerySource) *queravuev1.SlowQuerySource {
	//nolint:gosec // SlowQuerySourceKind mirrors the bounded protobuf enum constants.
	return &queravuev1.SlowQuerySource{Kind: queravuev1.SlowQuerySourceKind(s.Kind), Name: s.Name, Available: s.Available, Reason: toMonitorError(s.Reason)}
}

func unixMillis(t *time.Time) *int64 {
	if t == nil {
		return nil
	}
	ms := t.UnixMilli()
	return &ms
}

func slowQueryToProto(q engine.SlowQuery) *queravuev1.SlowQuery {
	//nolint:gosec // SlowQuerySourceKind mirrors the bounded protobuf enum constants.
	return &queravuev1.SlowQuery{Fingerprint: q.Fingerprint, Text: q.Text, Sample: q.Sample, Calls: q.Calls, TotalMs: q.TotalMs,
		MeanMs: q.MeanMs, MaxMs: q.MaxMs, Rows: q.Rows, Database: q.Database, User: q.User,
		FirstSeenUnixMs: unixMillis(q.FirstSeen), LastSeenUnixMs: unixMillis(q.LastSeen),
		Source: queravuev1.SlowQuerySourceKind(q.Source), Collection: q.Collection, Details: statEntries(q.Details)}
}

func topologyToProto(t engine.Topology) *queravuev1.Topology {
	//nolint:gosec // Topology enums mirror the bounded protobuf enum constants.
	out := &queravuev1.Topology{Kind: queravuev1.TopologyKind(t.Kind), CurrentMemberId: t.CurrentMemberID,
		ReadPreference: t.ReadPreference, Details: statEntries(t.Details)}
	for _, g := range t.Groups {
		group := &queravuev1.TopologyGroup{Name: g.Name, Kind: queravuev1.TopologyGroupKind(g.Kind), Details: statEntries(g.Details)} //nolint:gosec // see above
		for _, m := range g.Members {
			group.Members = append(group.Members, topologyMemberToProto(m))
		}
		out.Groups = append(out.Groups, group)
	}
	return out
}

func topologyMemberToProto(m engine.TopologyMember) *queravuev1.TopologyMember {
	return &queravuev1.TopologyMember{Id: m.ID, Address: m.Address, Role: queravuev1.TopologyRole(m.Role), State: m.State, //nolint:gosec // see above
		Healthy: m.Healthy, LagSeconds: m.LagSeconds, SyncSource: m.SyncSource, Priority: m.Priority, Votes: m.Votes,
		Version: m.Version, UptimeSeconds: m.UptimeSeconds, IsCurrent: m.IsCurrent, Details: statEntries(m.Details)}
}
