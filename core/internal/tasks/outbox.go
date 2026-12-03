package tasks

import (
	"context"
	"fmt"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Outbox limits (ADR 0032 §6).
const (
	OutboxCap         = 1000
	outboxFinishedTTL = 7 * 24 * time.Hour
)

// Outbox row states.
const (
	OutboxPending    = "pending"
	OutboxSent       = "sent"
	OutboxFailed     = "failed"
	OutboxSuppressed = "suppressed"
)

// OutboxEntry is one notification waiting for or past delivery.
type OutboxEntry struct {
	DeliveryID     string
	RunID          string
	ChannelID      string
	Event          Event
	Payload        []byte
	Status         string
	Attempts       int
	NextAttempt    time.Time
	LastHTTPStatus int
	LastAttempt    time.Time
	Created        time.Time
}

// EnqueueOutbox stores an entry. When the table is at OutboxCap the oldest
// finished rows go first, then the oldest pending ones.
func (s *RunStore) EnqueueOutbox(ctx context.Context, e OutboxEntry) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if _, err := s.db.ExecContext(ctx, `INSERT OR IGNORE INTO outbox
(delivery_id, run_id, channel_id, event, payload, status, attempts, next_attempt_ms, last_http_status, last_attempt_ms, created_ms)
VALUES (?,?,?,?,?,?,?,?,?,?,?)`,
		e.DeliveryID, e.RunID, e.ChannelID, string(e.Event), e.Payload, e.Status, e.Attempts,
		ms(e.NextAttempt), e.LastHTTPStatus, ms(e.LastAttempt), ms(e.Created)); err != nil {
		return fmt.Errorf("tasks: enqueue notification: %w", err)
	}
	return s.trimOutbox(ctx, e.Created)
}

func (s *RunStore) trimOutbox(ctx context.Context, now time.Time) error {
	if _, err := s.db.ExecContext(ctx, `DELETE FROM outbox WHERE status<>? AND created_ms<?`,
		OutboxPending, ms(now.Add(-outboxFinishedTTL))); err != nil {
		return fmt.Errorf("tasks: trim notifications: %w", err)
	}
	var count int
	if err := s.db.QueryRowContext(ctx, `SELECT COUNT(*) FROM outbox`).Scan(&count); err != nil {
		return fmt.Errorf("tasks: count notifications: %w", err)
	}
	if excess := count - OutboxCap; excess > 0 {
		if _, err := s.db.ExecContext(ctx, `DELETE FROM outbox WHERE id IN
(SELECT id FROM outbox ORDER BY (status=?) ASC, id ASC LIMIT ?)`, OutboxPending, excess); err != nil {
			return fmt.Errorf("tasks: cap notifications: %w", err)
		}
	}
	return nil
}

const outboxColumns = `delivery_id, run_id, channel_id, event, payload, status, attempts, next_attempt_ms, last_http_status, last_attempt_ms, created_ms`

func scanOutbox(row interface{ Scan(...any) error }) (OutboxEntry, error) {
	var e OutboxEntry
	var event string
	var next, last, created int64
	err := row.Scan(&e.DeliveryID, &e.RunID, &e.ChannelID, &event, &e.Payload, &e.Status, &e.Attempts, &next, &e.LastHTTPStatus, &last, &created)
	e.Event, e.NextAttempt, e.LastAttempt, e.Created = Event(event), fromMS(next), fromMS(last), fromMS(created)
	return e, err
}

// DueOutbox returns pending entries whose next attempt is at or before now.
func (s *RunStore) DueOutbox(ctx context.Context, now time.Time, limit int) ([]OutboxEntry, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	rows, err := s.db.QueryContext(ctx, `SELECT `+outboxColumns+` FROM outbox
WHERE status=? AND next_attempt_ms<=? ORDER BY next_attempt_ms, id LIMIT ?`, OutboxPending, ms(now), limit)
	if err != nil {
		return nil, fmt.Errorf("tasks: due notifications: %w", err)
	}
	defer func() { _ = rows.Close() }()
	var out []OutboxEntry
	for rows.Next() {
		e, err := scanOutbox(rows)
		if err != nil {
			return nil, fmt.Errorf("tasks: scan notification: %w", err)
		}
		out = append(out, e)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("tasks: read notifications: %w", err)
	}
	return out, nil
}

// NextOutboxDue returns the earliest next attempt among pending entries.
func (s *RunStore) NextOutboxDue(ctx context.Context) (time.Time, bool, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	var next *int64
	if err := s.db.QueryRowContext(ctx, `SELECT MIN(next_attempt_ms) FROM outbox WHERE status=?`, OutboxPending).Scan(&next); err != nil {
		return time.Time{}, false, fmt.Errorf("tasks: next notification: %w", err)
	}
	if next == nil {
		return time.Time{}, false, nil
	}
	return fromMS(*next), true, nil
}

// RecordOutboxAttempt stores the result of one attempt.
func (s *RunStore) RecordOutboxAttempt(ctx context.Context, deliveryID, status string, attempts int, next time.Time, httpStatus int, at time.Time) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if _, err := s.db.ExecContext(ctx, `UPDATE outbox SET status=?, attempts=?, next_attempt_ms=?, last_http_status=?, last_attempt_ms=?
WHERE delivery_id=?`, status, attempts, ms(next), httpStatus, ms(at), deliveryID); err != nil {
		return fmt.Errorf("tasks: record notification attempt: %w", err)
	}
	return nil
}

// DeleteOutboxForChannel drops every entry of a deleted channel.
func (s *RunStore) DeleteOutboxForChannel(ctx context.Context, channelID string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if _, err := s.db.ExecContext(ctx, `DELETE FROM outbox WHERE channel_id=?`, channelID); err != nil {
		return fmt.Errorf("tasks: delete channel notifications: %w", err)
	}
	return nil
}

// OutboxEntries lists the entries of one run, oldest first.
func (s *RunStore) OutboxEntries(ctx context.Context, runID string) ([]OutboxEntry, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	rows, err := s.db.QueryContext(ctx, `SELECT `+outboxColumns+` FROM outbox WHERE run_id=? ORDER BY id`, runID)
	if err != nil {
		return nil, fmt.Errorf("tasks: run notifications: %w", err)
	}
	defer func() { _ = rows.Close() }()
	var out []OutboxEntry
	for rows.Next() {
		e, err := scanOutbox(rows)
		if err != nil {
			return nil, fmt.Errorf("tasks: scan notification: %w", err)
		}
		out = append(out, e)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("tasks: read notifications: %w", err)
	}
	return out, nil
}

// DeliveryStatusProto maps an outbox state.
func DeliveryStatusProto(status string) queravuev1.DeliveryStatus {
	switch status {
	case OutboxPending:
		return queravuev1.DeliveryStatus_DELIVERY_STATUS_PENDING
	case OutboxSent:
		return queravuev1.DeliveryStatus_DELIVERY_STATUS_SENT
	case OutboxFailed:
		return queravuev1.DeliveryStatus_DELIVERY_STATUS_FAILED
	case OutboxSuppressed:
		return queravuev1.DeliveryStatus_DELIVERY_STATUS_SUPPRESSED
	}
	return queravuev1.DeliveryStatus_DELIVERY_STATUS_UNSPECIFIED
}
