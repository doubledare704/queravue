package notify

import (
	"context"
	"encoding/json"
	"errors"
	"sync"
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/tasks"
)

// Delivery limits (ADR 0032 §6).
const (
	MaxAttempts     = 5
	FirstBackoff    = 10 * time.Second
	MaxBackoff      = 10 * time.Minute
	Expiry          = 24 * time.Hour
	maxRetryAfter   = time.Hour
	idlePoll        = 30 * time.Second
	dueBatch        = 50
	parallelSenders = 4
)

func timestampOf(t time.Time) *timestamppb.Timestamp { return timestamppb.New(t) }

// Backoff is the wait before the attempt that follows attempt number attempts.
func Backoff(attempts int) time.Duration {
	d := FirstBackoff
	for i := 1; i < attempts && d < MaxBackoff; i++ {
		d *= 2
	}
	return min(d, MaxBackoff)
}

// Run delivers due outbox rows until ctx ends. Rows survive restarts.
func (s *Service) Run(ctx context.Context) {
	for {
		s.deliverDue(ctx)
		wait := idlePoll
		if next, ok, err := s.cfg.Runs.NextOutboxDue(ctx); err == nil && ok {
			wait = min(max(next.Sub(s.cfg.Clock.Now()), 0), idlePoll)
		}
		timer := s.cfg.Clock.NewTimer(wait)
		select {
		case <-ctx.Done():
			timer.Stop()
			return
		case <-s.wake:
			timer.Stop()
		case <-timer.C():
		}
	}
}

// DeliverDue sends every row that is due now and waits for the sends to end.
func (s *Service) DeliverDue(ctx context.Context) { s.deliverDue(ctx) }

func (s *Service) deliverDue(ctx context.Context) {
	entries, err := s.cfg.Runs.DueOutbox(ctx, s.cfg.Clock.Now(), dueBatch)
	if err != nil {
		s.cfg.Logger.Warn("notify: read outbox", "err", err)
		return
	}
	var wg sync.WaitGroup
	slots := make(chan struct{}, parallelSenders)
	for _, e := range entries {
		if _, busy := s.inflight.LoadOrStore(e.DeliveryID, struct{}{}); busy {
			continue
		}
		slots <- struct{}{}
		wg.Add(1)
		go func() {
			defer func() { <-slots; s.inflight.Delete(e.DeliveryID); wg.Done() }()
			s.attempt(ctx, e)
		}()
	}
	wg.Wait()
}

func (s *Service) attempt(ctx context.Context, e tasks.OutboxEntry) {
	defer func() {
		if r := recover(); r != nil {
			s.cfg.Logger.Error("notify: sender panicked", "panic", r)
			s.record(ctx, e, tasks.OutboxFailed, e.Attempts+1, time.Time{}, 0)
		}
	}()
	now := s.cfg.Clock.Now()
	if now.Sub(e.Created) >= Expiry {
		s.record(ctx, e, tasks.OutboxFailed, e.Attempts, time.Time{}, e.LastHTTPStatus)
		return
	}
	var rec record
	channel, found := s.cfg.Channels.Get(e.ChannelID)
	if err := json.Unmarshal(e.Payload, &rec); err != nil || !found {
		s.record(ctx, e, tasks.OutboxFailed, e.Attempts, time.Time{}, e.LastHTTPStatus)
		return
	}
	sendCtx, cancel := context.WithTimeout(ctx, httpTimeout+5*time.Second)
	defer cancel()
	out := s.deliver(sendCtx, channel, rec.Notification, e.DeliveryID)
	attempts := e.Attempts + 1
	switch {
	case out.delivered():
		s.record(ctx, e, tasks.OutboxSent, attempts, time.Time{}, out.httpStatus)
	case out.final || attempts >= MaxAttempts:
		s.logFailure(e, out)
		s.record(ctx, e, tasks.OutboxFailed, attempts, time.Time{}, out.httpStatus)
	default:
		wait := max(Backoff(attempts), min(out.retryAfter, maxRetryAfter))
		next := now.Add(wait)
		if next.Sub(e.Created) >= Expiry {
			s.record(ctx, e, tasks.OutboxFailed, attempts, time.Time{}, out.httpStatus)
			return
		}
		s.record(ctx, e, tasks.OutboxPending, attempts, next, out.httpStatus)
	}
}

func (s *Service) logFailure(e tasks.OutboxEntry, out sendOutcome) {
	reason := "gave up"
	if errors.Is(out.err, ErrSecretsLocked) {
		reason = "secret store locked"
	}
	s.cfg.Logger.Warn("notify: delivery failed", "channel", e.ChannelID, "http_status", out.httpStatus, "reason", reason)
}

func (s *Service) record(ctx context.Context, e tasks.OutboxEntry, status string, attempts int, next time.Time, httpStatus int) {
	err := s.cfg.Runs.RecordOutboxAttempt(context.WithoutCancel(ctx), e.DeliveryID, status, attempts, next, httpStatus, s.cfg.Clock.Now())
	if err != nil {
		s.cfg.Logger.Warn("notify: record delivery", "err", err)
	}
}
