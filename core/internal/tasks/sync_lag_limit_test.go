package tasks

import (
	"errors"
	"testing"
	"time"

	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestSyncLagLimitBounds(t *testing.T) {
	for _, tc := range []struct {
		seconds uint32
		limit   time.Duration
		valid   bool
	}{
		{0, 30 * time.Minute, true},
		{1, time.Second, false},
		{59, 59 * time.Second, false},
		{60, time.Minute, true},
		{90 * 60, 90 * time.Minute, true},
		{86400, 24 * time.Hour, true},
		{86401, 86401 * time.Second, false},
	} {
		spec := &v1.SyncSpec{LagLimitSeconds: tc.seconds}
		if got := syncLagLimit(spec); got != tc.limit {
			t.Errorf("%d s: limit %v, want %v", tc.seconds, got, tc.limit)
		}
		err := validateSyncLagLimit(spec)
		if (err == nil) != tc.valid {
			t.Errorf("%d s: validation error %v, want valid=%v", tc.seconds, err, tc.valid)
		}
		var runErr *RunError
		if err != nil && (!errors.As(err, &runErr) || runErr.Kind != ErrorMapping) {
			t.Errorf("%d s: error kind %v", tc.seconds, err)
		}
	}
}

func TestSyncLagLimitKeepsCheckpoint(t *testing.T) {
	spec := &v1.SyncSpec{SourceConnectionId: "a", TargetConnectionId: "b"}
	changed := &v1.SyncSpec{SourceConnectionId: "a", TargetConnectionId: "b", LagLimitSeconds: 3600}
	if checkpointHash(spec) != checkpointHash(changed) {
		t.Fatal("changing the lag limit would discard the checkpoint and force a re-copy")
	}
	if syncSpecHash(spec) == syncSpecHash(changed) {
		t.Fatal("changing the lag limit must ask for confirmation again")
	}
}
