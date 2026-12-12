package tasks

import (
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/changesource"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestSlotReminderDue(t *testing.T) {
	const limit = 100
	at := time.Date(2026, 12, 12, 10, 0, 0, 0, time.UTC)
	cases := []struct {
		name     string
		last     slotReminder
		after    time.Duration
		retained uint64
		want     bool
	}{
		{"under limit", slotReminder{}, 0, limit, false},
		{"first notice", slotReminder{}, 0, limit + 1, true},
		{"grown a limit within the hour", slotReminder{at: at, bytes: 150}, 59 * time.Minute, 400, false},
		{"grown a limit after an hour", slotReminder{at: at, bytes: 150}, time.Hour, 250, true},
		{"grown less than a limit", slotReminder{at: at, bytes: 150}, 23 * time.Hour, 249, false},
		{"a day passed", slotReminder{at: at, bytes: 150}, 24 * time.Hour, 151, true},
		{"a day passed but under limit", slotReminder{at: at, bytes: 150}, 48 * time.Hour, limit, false},
	}
	for _, c := range cases {
		t.Run(c.name, func(t *testing.T) {
			if got := slotReminderDue(c.last, at.Add(c.after), c.retained, limit); got != c.want {
				t.Fatalf("slotReminderDue = %v, want %v", got, c.want)
			}
		})
	}
}

func TestUnboundedSlotWAL(t *testing.T) {
	limited := changesource.Report{Checks: []changesource.Check{{Name: "max_slot_wal_keep_size"}, {Name: "wal_level", Warning: true}}}
	if unboundedSlotWAL(limited) {
		t.Fatal("a limited source counts as unbounded")
	}
	unbounded := changesource.Report{Checks: []changesource.Check{{Name: "max_slot_wal_keep_size", Warning: true}}}
	if !unboundedSlotWAL(unbounded) {
		t.Fatal("an unbounded source passes")
	}
}

func TestCheckpointHashIgnoresUnboundedWALConsent(t *testing.T) {
	spec := &queravuev1.SyncSpec{SourceConnectionId: "source", TargetConnectionId: "target"}
	accepted := &queravuev1.SyncSpec{SourceConnectionId: "source", TargetConnectionId: "target", AllowUnboundedWal: true}
	if checkpointHash(spec) != checkpointHash(accepted) {
		t.Fatal("accepting unbounded WAL must keep the checkpoint")
	}
}
