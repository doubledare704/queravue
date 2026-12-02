// Package schedule evaluates job triggers (cron, interval, once) in IANA time
// zones; DST rules are in docs/tasks-schedule.md.
package schedule

import "time"

// WallClock strips the monotonic reading, which does not advance while the
// machine sleeps (docs/agent-spike.md).
func WallClock(t time.Time) time.Time { return t.Round(0) }

// WallElapsed is the wall-clock distance from one reading to another.
func WallElapsed(from, to time.Time) time.Duration {
	return WallClock(to).Sub(WallClock(from))
}

// ClockJumped reports a wake or clock change: the wall clock moved back, or
// forward by more than two slices (ADR 0030 §7).
func ClockJumped(previousTick, now time.Time, slice time.Duration) bool {
	elapsed := WallElapsed(previousTick, now)
	return elapsed < 0 || elapsed > 2*slice
}
