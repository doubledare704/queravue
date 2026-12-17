package mcp

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"log/slog"
	"runtime/debug"
	"sync"
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

// Bounds of the approval queue (ADR 0042 §2).
const (
	ApprovalTimeout   = 120 * time.Second
	maxPending        = 20
	watcherBuffer     = 64
	notifyInterval    = 10 * time.Second
	notifyTimeout     = 5 * time.Second
	revokeCheckPeriod = 2 * time.Second
)

// Timer is the part of time.Timer the queue uses.
type Timer interface {
	C() <-chan time.Time
	Stop() bool
}

// Clock lets tests drive the 120 s timeout.
type Clock interface {
	Now() time.Time
	NewTimer(d time.Duration) Timer
}

type realClock struct{}

type realTimer struct{ *time.Timer }

func (realClock) Now() time.Time                 { return time.Now() }
func (realClock) NewTimer(d time.Duration) Timer { return realTimer{time.NewTimer(d)} }
func (t realTimer) C() <-chan time.Time          { return t.Timer.C }

// ApprovalsConfig wires the queue. Notifier may be nil.
type ApprovalsConfig struct {
	Clock    Clock
	Notifier tasks.Notifier
	Log      *slog.Logger
}

type pendingWrite struct {
	info    *queravuev1.McpApproval
	outcome chan queravuev1.ApprovalOutcome
}

type watcher struct {
	events chan *queravuev1.WatchApprovalsResponse
}

// Approvals holds writes waiting for a person's decision. It lives in memory
// and dies with core.
type Approvals struct {
	clock    Clock
	notifier tasks.Notifier
	log      *slog.Logger

	mu          sync.Mutex
	pending     map[string]*pendingWrite
	watchers    map[*watcher]struct{}
	lastNotify  time.Time
	notifyGroup sync.WaitGroup
	closed      bool
}

// NewApprovals returns an empty queue.
func NewApprovals(cfg ApprovalsConfig) *Approvals {
	a := &Approvals{clock: cfg.Clock, notifier: cfg.Notifier, log: cfg.Log,
		pending: map[string]*pendingWrite{}, watchers: map[*watcher]struct{}{}}
	if a.clock == nil {
		a.clock = realClock{}
	}
	if a.log == nil {
		a.log = slog.Default()
	}
	return a
}

// Close stops delivering notifications and ends every watcher.
func (a *Approvals) Close() {
	a.mu.Lock()
	a.closed = true
	for id, p := range a.pending {
		delete(a.pending, id)
		p.outcome <- queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_CANCELLED
	}
	for w := range a.watchers {
		delete(a.watchers, w)
		close(w.events)
	}
	a.mu.Unlock()
	a.notifyGroup.Wait()
}

// Watch registers a watcher. Its channel first holds every pending approval,
// then live events; it is closed when the watcher falls behind or on Close.
func (a *Approvals) Watch() (events <-chan *queravuev1.WatchApprovalsResponse, stop func()) {
	w := &watcher{events: make(chan *queravuev1.WatchApprovalsResponse, watcherBuffer)}
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.closed {
		close(w.events)
		return w.events, func() {}
	}
	for _, p := range a.pending {
		select {
		case w.events <- pendingEvent(p.info):
		default:
		}
	}
	a.watchers[w] = struct{}{}
	return w.events, func() {
		a.mu.Lock()
		defer a.mu.Unlock()
		if _, ok := a.watchers[w]; ok {
			delete(a.watchers, w)
			close(w.events)
		}
	}
}

func (a *Approvals) hasApprover() bool {
	a.mu.Lock()
	defer a.mu.Unlock()
	return len(a.watchers) > 0
}

func pendingEvent(info *queravuev1.McpApproval) *queravuev1.WatchApprovalsResponse {
	return &queravuev1.WatchApprovalsResponse{Event: &queravuev1.WatchApprovalsResponse_Pending{Pending: info}}
}

// broadcastLocked drops a watcher whose buffer is full; it re-attaches and gets a fresh snapshot.
func (a *Approvals) broadcastLocked(ev *queravuev1.WatchApprovalsResponse) {
	for w := range a.watchers {
		select {
		case w.events <- ev:
		default:
			delete(a.watchers, w)
			close(w.events)
		}
	}
}

type queued struct {
	client, connectionID, connectionName, statement, class string
}

// enqueue adds a pending write, or reports false when the queue is full or no
// watcher is attached.
func (a *Approvals) enqueue(q queued) (id string, p *pendingWrite, ok bool) {
	now := a.clock.Now()
	var raw [8]byte
	_, _ = rand.Read(raw[:])
	id = hex.EncodeToString(raw[:])
	p = &pendingWrite{outcome: make(chan queravuev1.ApprovalOutcome, 1), info: &queravuev1.McpApproval{
		Id: id, ClientName: q.client, ConnectionId: q.connectionID, ConnectionName: q.connectionName,
		Statement: q.statement, Classification: q.class,
		CreatedAt: timestamppb.New(now), ExpiresAt: timestamppb.New(now.Add(ApprovalTimeout)),
	}}
	a.mu.Lock()
	defer a.mu.Unlock()
	if a.closed || len(a.watchers) == 0 || len(a.pending) >= maxPending {
		return "", nil, false
	}
	a.pending[id] = p
	a.broadcastLocked(pendingEvent(p.info))
	a.notifyLocked(q, now)
	return id, p, true
}

// resolve ends a pending write once; later calls report false.
func (a *Approvals) resolve(id string, outcome queravuev1.ApprovalOutcome) bool {
	a.mu.Lock()
	defer a.mu.Unlock()
	p, ok := a.pending[id]
	if !ok {
		return false
	}
	delete(a.pending, id)
	p.outcome <- outcome
	a.broadcastLocked(&queravuev1.WatchApprovalsResponse{Event: &queravuev1.WatchApprovalsResponse_Resolved{
		Resolved: &queravuev1.ApprovalResolved{Id: id, Outcome: outcome}}})
	return true
}

// Decide applies a person's answer; false means it had already ended.
func (a *Approvals) Decide(id string, decision queravuev1.ApprovalDecision) bool {
	switch decision {
	case queravuev1.ApprovalDecision_APPROVAL_DECISION_APPROVE:
		return a.resolve(id, queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_APPROVED)
	case queravuev1.ApprovalDecision_APPROVAL_DECISION_DENY:
		return a.resolve(id, queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_DENIED)
	}
	return false
}

// notifyLocked sends at most one desktop notification per notifyInterval; the
// body names no statement text.
func (a *Approvals) notifyLocked(q queued, now time.Time) {
	if a.notifier == nil || (!a.lastNotify.IsZero() && now.Sub(a.lastNotify) < notifyInterval) {
		return
	}
	a.lastNotify = now
	n := tasks.Notification{Status: tasks.StatusNeedsAttention, Title: "Queravue: a write needs your approval",
		Detail: q.client + " wants to change " + q.connectionName}
	a.notifyGroup.Add(1)
	go func() {
		defer a.notifyGroup.Done()
		defer func() {
			if r := recover(); r != nil {
				a.log.Error("mcp: approval notification panic", "panic", r, "stack", string(debug.Stack()))
				crashreport.Record("mcp: approval notification panic", r)
			}
		}()
		ctx, cancel := context.WithTimeout(context.Background(), notifyTimeout)
		defer cancel()
		if err := a.notifier.Notify(ctx, n); err != nil {
			a.log.Warn("mcp: approval notification", "err", err)
		}
	}()
}
