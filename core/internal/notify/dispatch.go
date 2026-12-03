package notify

import (
	"context"
	"encoding/json"

	"github.com/google/uuid"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

// record is the outbox payload: the notification as it will be sent, with the
// engine message already redacted, or dropped when the channel does not want it.
type record struct {
	ChannelName  string             `json:"channel_name"`
	Notification tasks.Notification `json:"notification"`
}

var _ tasks.RunSink = (*Service)(nil)

func eventMatches(events []queravuev1.NotifyEvent, event tasks.Event) bool {
	for _, e := range events {
		switch {
		case e == queravuev1.NotifyEvent_NOTIFY_EVENT_FAILURE && event == tasks.EventFailure,
			e == queravuev1.NotifyEvent_NOTIFY_EVENT_SUCCESS && event == tasks.EventSuccess,
			e == queravuev1.NotifyEvent_NOTIFY_EVENT_MISSED && event == tasks.EventMissed:
			return true
		}
	}
	return false
}

// Emit implements tasks.RunSink: it matches the job's rules to channels and
// queues one outbox row per match. It never blocks or fails the run.
func (s *Service) Emit(ctx context.Context, job *queravuev1.Job, n tasks.Notification) {
	now := s.cfg.Clock.Now()
	queued := false
	for _, rule := range job.GetNotify() {
		if !eventMatches(rule.GetEvents(), n.Event) {
			continue
		}
		channel, ok := s.cfg.Channels.Get(rule.GetChannelId())
		if !ok {
			continue
		}
		perChannel := n
		perChannel.HeldBack = 0
		status := tasks.OutboxPending
		if n.Event == tasks.EventFailure {
			allowed, held := s.limiter.allow(n.JobID, channel.ID, now)
			if !allowed {
				status = tasks.OutboxSuppressed
			}
			perChannel.HeldBack = held
		}
		if channel.IncludeErrorMessage && perChannel.ErrorMessage != "" {
			perChannel.ErrorMessage = RedactMessage(perChannel.ErrorMessage)
		} else {
			perChannel.ErrorMessage = ""
		}
		payload, err := json.Marshal(record{ChannelName: channel.Name, Notification: perChannel})
		if err != nil {
			s.cfg.Logger.Warn("notify: encode notification", "err", err)
			continue
		}
		err = s.cfg.Runs.EnqueueOutbox(ctx, tasks.OutboxEntry{
			DeliveryID: uuid.NewString(), RunID: n.RunID, ChannelID: channel.ID, Event: n.Event,
			Payload: payload, Status: status, NextAttempt: now, Created: now,
		})
		if err != nil {
			s.cfg.Logger.Warn("notify: queue notification", "err", err)
			continue
		}
		queued = queued || status == tasks.OutboxPending
	}
	if queued {
		select {
		case s.wake <- struct{}{}:
		default:
		}
	}
}

// Deliveries returns the notification deliveries of a run for the run detail.
func (s *Service) Deliveries(ctx context.Context, runID string) ([]*queravuev1.NotificationDelivery, error) {
	entries, err := s.cfg.Runs.OutboxEntries(ctx, runID)
	if err != nil {
		return nil, err
	}
	out := make([]*queravuev1.NotificationDelivery, 0, len(entries))
	for _, e := range entries {
		d := &queravuev1.NotificationDelivery{
			ChannelId: e.ChannelID, Status: tasks.DeliveryStatusProto(e.Status),
			Attempts:       uint32(max(e.Attempts, 0)),       //nolint:gosec // at most 5
			LastHttpStatus: uint32(max(e.LastHTTPStatus, 0)), //nolint:gosec // an HTTP status
		}
		var rec record
		if json.Unmarshal(e.Payload, &rec) == nil {
			d.ChannelName = rec.ChannelName
		}
		if ch, ok := s.cfg.Channels.Get(e.ChannelID); ok {
			d.ChannelName = ch.Name
		}
		if !e.LastAttempt.IsZero() {
			d.LastAttemptAt = timestampOf(e.LastAttempt)
		}
		out = append(out, d)
	}
	return out, nil
}
