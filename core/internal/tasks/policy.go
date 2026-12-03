package tasks

import (
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Limits and defaults from ADR 0030.
const (
	MaxTriggers          = 8
	DefaultTimeout       = time.Hour
	MinTimeout           = 10 * time.Second
	MaxTimeout           = 24 * time.Hour
	DefaultCatchUpWindow = 6 * time.Hour
	DefaultBackoff       = 30 * time.Second
	DefaultBackoffFactor = 2.0
	DefaultBackoffCap    = 10 * time.Minute
	JitterFraction       = 0.2
	AbandonAfter         = 30 * time.Second
	QueueWaitLimit       = 30 * time.Minute
	QueueCap             = 50
	DefaultConcurrency   = 2
	AuthPauseThreshold   = 3
	SliceLength          = 30 * time.Second
)

// EffectivePolicy is a job's policy with every default applied.
type EffectivePolicy struct {
	Overlap       queravuev1.OverlapPolicy
	Timeout       time.Duration
	MaxAttempts   int
	Backoff       time.Duration
	BackoffFactor float64
	BackoffCap    time.Duration
	CatchUp       queravuev1.CatchUpPolicy
	CatchUpWindow time.Duration
}

// PolicyOf applies the ADR 0030 defaults to a stored policy.
func PolicyOf(p *queravuev1.JobPolicy) EffectivePolicy {
	e := EffectivePolicy{
		Overlap:       p.GetOverlap(),
		Timeout:       time.Duration(p.GetTimeoutSeconds()) * time.Second,
		MaxAttempts:   int(p.GetRetry().GetMaxAttempts()),
		Backoff:       time.Duration(p.GetRetry().GetInitialBackoffSeconds()) * time.Second,
		BackoffFactor: p.GetRetry().GetFactor(),
		BackoffCap:    time.Duration(p.GetRetry().GetMaxBackoffSeconds()) * time.Second,
		CatchUp:       p.GetCatchUp(),
		CatchUpWindow: time.Duration(p.GetCatchUpWindowSeconds()) * time.Second,
	}
	if e.Overlap == queravuev1.OverlapPolicy_OVERLAP_POLICY_UNSPECIFIED {
		e.Overlap = queravuev1.OverlapPolicy_OVERLAP_POLICY_SKIP
	}
	if e.Timeout <= 0 {
		e.Timeout = DefaultTimeout
	}
	if e.MaxAttempts < 1 {
		e.MaxAttempts = 1
	}
	if e.Backoff <= 0 {
		e.Backoff = DefaultBackoff
	}
	if e.BackoffFactor < 1 {
		e.BackoffFactor = DefaultBackoffFactor
	}
	if e.BackoffCap <= 0 {
		e.BackoffCap = DefaultBackoffCap
	}
	if e.CatchUp == queravuev1.CatchUpPolicy_CATCH_UP_POLICY_UNSPECIFIED {
		e.CatchUp = queravuev1.CatchUpPolicy_CATCH_UP_POLICY_RUN_ONCE
	}
	if e.CatchUpWindow <= 0 {
		e.CatchUpWindow = DefaultCatchUpWindow
	}
	return e
}

// RetryDelay is the wait before attempt number nextAttempt (2 for the first
// retry). unit in [0,1) places the 20% jitter; 0.5 means none.
func (p EffectivePolicy) RetryDelay(nextAttempt int, unit float64) time.Duration {
	delay := float64(p.Backoff)
	for i := 2; i < nextAttempt; i++ {
		delay *= p.BackoffFactor
		if delay >= float64(p.BackoffCap) {
			break
		}
	}
	delay = min(delay, float64(p.BackoffCap))
	delay *= 1 + JitterFraction*(2*unit-1)
	return time.Duration(delay)
}

// Retryable reports whether a failure of this kind is worth another attempt.
func Retryable(kind ErrorKind) bool {
	switch kind {
	case ErrorNetwork, ErrorTunnelLost, ErrorTimeout, ErrorSecretsLocked, ErrorServer:
		return true
	}
	return false
}
