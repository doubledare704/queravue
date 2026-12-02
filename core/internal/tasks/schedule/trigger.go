package schedule

import (
	"errors"
	"fmt"
	"time"
)

// MinInterval is the shortest allowed fixed-rate interval.
const MinInterval = 60 * time.Second

// TriggerKind selects how a Trigger computes its fires.
type TriggerKind uint8

// Trigger kinds.
const (
	KindCron TriggerKind = iota + 1
	KindInterval
	KindOnce
)

// Trigger is one validated schedule of a job.
type Trigger struct {
	id     string
	kind   TriggerKind
	loc    *time.Location
	cron   *Cron
	every  time.Duration
	anchor time.Time
	at     time.Time
}

// Fire is one scheduled instant with the zone offset in force at that instant.
type Fire struct {
	At            time.Time
	OffsetSeconds int
	ZoneName      string
}

// NewCron builds a cron trigger evaluated in loc.
func NewCron(id, expr string, loc *time.Location) (Trigger, error) {
	if loc == nil {
		return Trigger{}, errors.New("schedule: cron trigger needs a time zone")
	}
	cron, err := ParseCron(expr)
	if err != nil {
		return Trigger{}, err
	}
	return Trigger{id: id, kind: KindCron, loc: loc, cron: cron}, nil
}

// NewInterval builds a fixed-rate trigger: anchor, anchor+every, anchor+2*every...
func NewInterval(id string, every time.Duration, anchor time.Time, loc *time.Location) (Trigger, error) {
	if every < MinInterval {
		return Trigger{}, fmt.Errorf("schedule: interval %s is below the minimum %s", every, MinInterval)
	}
	if loc == nil {
		loc = time.UTC
	}
	return Trigger{id: id, kind: KindInterval, loc: loc, every: every, anchor: WallClock(anchor)}, nil
}

// NewOnce builds a trigger that fires a single time.
func NewOnce(id string, at time.Time, loc *time.Location) Trigger {
	if loc == nil {
		loc = time.UTC
	}
	return Trigger{id: id, kind: KindOnce, loc: loc, at: WallClock(at)}
}

// ID returns the trigger id used in the fire identity (job, trigger, instant).
func (t Trigger) ID() string { return t.id }

// Kind returns the trigger kind.
func (t Trigger) Kind() TriggerKind { return t.kind }

// Location returns the zone fires are reported in.
func (t Trigger) Location() *time.Location { return t.loc }

// Next returns the first fire strictly after the given instant.
func (t Trigger) Next(after time.Time) (time.Time, bool) {
	after = WallClock(after)
	switch t.kind {
	case KindCron:
		return t.cron.Next(after, t.loc)
	case KindInterval:
		return t.nextInterval(after), true
	case KindOnce:
		if t.at.After(after) {
			return t.at.In(t.loc), true
		}
	}
	return time.Time{}, false
}

func (t Trigger) nextInterval(after time.Time) time.Time {
	if after.Before(t.anchor) {
		return t.anchor.In(t.loc)
	}
	completed := after.Sub(t.anchor) / t.every
	return t.anchor.Add((completed + 1) * t.every).In(t.loc)
}

// FiresBetween lists up to limit fires in (from, to]. truncated reports that
// more fires remain inside the window.
func FiresBetween(t Trigger, from, to time.Time, limit int) (fires []time.Time, truncated bool) {
	if limit <= 0 || !WallClock(to).After(WallClock(from)) {
		return nil, false
	}
	cursor := from
	for len(fires) < limit {
		next, ok := t.Next(cursor)
		if !ok || next.After(to) {
			return fires, false
		}
		fires = append(fires, next)
		cursor = next
	}
	next, ok := t.Next(cursor)
	return fires, ok && !next.After(to)
}

// Preview lists the next count fires after from with their zone offsets.
func Preview(t Trigger, from time.Time, count int) []Fire {
	var fires []Fire
	cursor := from
	for len(fires) < count {
		next, ok := t.Next(cursor)
		if !ok {
			break
		}
		name, offset := next.Zone()
		fires = append(fires, Fire{At: next, OffsetSeconds: offset, ZoneName: name})
		cursor = next
	}
	return fires
}
