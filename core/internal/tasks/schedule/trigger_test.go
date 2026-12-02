package schedule

import (
	"testing"
	"time"
)

func TestIntervalFixedRateIgnoresDST(t *testing.T) {
	loc := mustZone(t, "America/New_York")
	anchor := utc(2025, 3, 8, 12, 0)
	trigger, err := NewInterval("i", 6*time.Hour, anchor, loc)
	if err != nil {
		t.Fatal(err)
	}
	cursor := utc(2025, 3, 8, 12, 0)
	var offsets []int
	for i := 0; i < 8; i++ {
		next, _ := trigger.Next(cursor)
		if next.Sub(cursor) != 6*time.Hour {
			t.Fatalf("step %d = %v, want 6h", i, next.Sub(cursor))
		}
		_, offset := next.Zone()
		offsets = append(offsets, offset)
		cursor = next
	}
	if offsets[0] != -5*3600 || offsets[len(offsets)-1] != -4*3600 {
		t.Errorf("offsets = %v, want EST then EDT", offsets)
	}
}

func TestIntervalBeforeAndOnAnchor(t *testing.T) {
	anchor := utc(2025, 1, 1, 0, 0)
	trigger, _ := NewInterval("i", time.Hour, anchor, nil)
	tests := []struct{ after, want time.Time }{
		{anchor.Add(-24 * time.Hour), anchor},
		{anchor, anchor.Add(time.Hour)},
		{anchor.Add(59 * time.Minute), anchor.Add(time.Hour)},
		{anchor.Add(time.Hour), anchor.Add(2 * time.Hour)},
		{anchor.Add(1000*time.Hour + time.Second), anchor.Add(1001 * time.Hour)},
	}
	for _, tt := range tests {
		if got, ok := trigger.Next(tt.after); !ok || !got.Equal(tt.want) {
			t.Errorf("Next(%v) = %v, want %v", tt.after, got, tt.want)
		}
	}
}

func TestIntervalMinimum(t *testing.T) {
	if _, err := NewInterval("i", 59*time.Second, time.Now(), nil); err == nil {
		t.Error("59s interval accepted")
	}
	if _, err := NewInterval("i", 60*time.Second, time.Now(), nil); err != nil {
		t.Errorf("60s interval rejected: %v", err)
	}
}

func TestOnceFiresOnlyWhenInFuture(t *testing.T) {
	at := utc(2025, 6, 1, 12, 0)
	trigger := NewOnce("o", at, nil)
	if got, ok := trigger.Next(at.Add(-time.Second)); !ok || !got.Equal(at) {
		t.Errorf("before: %v %v", got, ok)
	}
	if _, ok := trigger.Next(at); ok {
		t.Error("fires again at its own instant")
	}
}

func TestNewCronRequiresZoneAndValidExpression(t *testing.T) {
	if _, err := NewCron("c", "* * * * *", nil); err == nil {
		t.Error("nil zone accepted")
	}
	if _, err := NewCron("c", "nope", time.UTC); err == nil {
		t.Error("bad expression accepted")
	}
}

func TestFiresBetweenBoundsAndLimit(t *testing.T) {
	trigger, _ := NewCron("c", "0 * * * *", time.UTC)
	from, to := utc(2025, 1, 1, 10, 0), utc(2025, 1, 1, 13, 0)
	tests := []struct {
		name      string
		from, to  time.Time
		limit     int
		want      []time.Time
		truncated bool
	}{
		{"excludes from and includes to", from, to, 10,
			[]time.Time{utc(2025, 1, 1, 11, 0), utc(2025, 1, 1, 12, 0), utc(2025, 1, 1, 13, 0)}, false},
		{"limit truncates", from, to, 2, []time.Time{utc(2025, 1, 1, 11, 0), utc(2025, 1, 1, 12, 0)}, true},
		{"limit equal to count is not truncated", from, to, 3,
			[]time.Time{utc(2025, 1, 1, 11, 0), utc(2025, 1, 1, 12, 0), utc(2025, 1, 1, 13, 0)}, false},
		{"empty window", from, from, 10, nil, false},
		{"reversed window", to, from, 10, nil, false},
		{"zero limit", from, to, 0, nil, false},
		{"no fire inside", utc(2025, 1, 1, 10, 1), utc(2025, 1, 1, 10, 59), 10, nil, false},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			got, truncated := FiresBetween(trigger, tt.from, tt.to, tt.limit)
			if truncated != tt.truncated || len(got) != len(tt.want) {
				t.Fatalf("got %v truncated=%v, want %v truncated=%v", got, truncated, tt.want, tt.truncated)
			}
			for i := range got {
				if !got[i].Equal(tt.want[i]) {
					t.Errorf("fire %d = %v, want %v", i, got[i], tt.want[i])
				}
			}
		})
	}
}

func TestFiresBetweenOnceAndInterval(t *testing.T) {
	once := NewOnce("o", utc(2025, 1, 1, 12, 0), nil)
	if got, _ := FiresBetween(once, utc(2025, 1, 1, 0, 0), utc(2025, 1, 2, 0, 0), 5); len(got) != 1 {
		t.Errorf("once fires = %v", got)
	}
	interval, _ := NewInterval("i", time.Hour, utc(2025, 1, 1, 0, 0), nil)
	if got, trunc := FiresBetween(interval, utc(2025, 1, 1, 0, 0), utc(2025, 1, 2, 0, 0), 100); len(got) != 24 || trunc {
		t.Errorf("interval fires = %d truncated=%v", len(got), trunc)
	}
}

func TestFiresBetweenManyFiresIsFast(t *testing.T) {
	trigger, _ := NewCron("c", "* * * * *", mustZone(t, "Europe/Kyiv"))
	from := utc(2025, 1, 1, 0, 0)
	got, truncated := FiresBetween(trigger, from, from.AddDate(1, 0, 0), 20000)
	if len(got) != 20000 || !truncated {
		t.Errorf("got %d fires truncated=%v", len(got), truncated)
	}
}

func TestPreviewCarriesZoneOffsets(t *testing.T) {
	trigger, _ := NewCron("c", "0 12 * * *", mustZone(t, "Europe/Kyiv"))
	fires := Preview(trigger, utc(2025, 3, 28, 12, 0), 3)
	wantOffsets := []int{2 * 3600, 3 * 3600, 3 * 3600}
	wantNames := []string{"EET", "EEST", "EEST"}
	if len(fires) != 3 {
		t.Fatalf("got %d fires", len(fires))
	}
	for i, fire := range fires {
		if fire.OffsetSeconds != wantOffsets[i] || fire.ZoneName != wantNames[i] {
			t.Errorf("fire %d = %+v, want offset %d zone %s", i, fire, wantOffsets[i], wantNames[i])
		}
	}
	if got := Preview(NewOnce("o", utc(2025, 1, 1, 0, 0), nil), utc(2026, 1, 1, 0, 0), 3); len(got) != 0 {
		t.Errorf("exhausted trigger previews %v", got)
	}
	if Preview(trigger, utc(2025, 1, 1, 0, 0), 0) != nil {
		t.Error("count 0 returned fires")
	}
}

func TestLoadZone(t *testing.T) {
	for _, name := range []string{"Europe/Kyiv", "America/New_York", "Australia/Lord_Howe", "UTC"} {
		if _, err := LoadZone(name); err != nil {
			t.Errorf("LoadZone(%q): %v", name, err)
		}
	}
	for _, name := range []string{"", "Local", "Nope/Nowhere"} {
		if _, err := LoadZone(name); err == nil {
			t.Errorf("LoadZone(%q) succeeded", name)
		}
	}
}

func TestWallClockHelpers(t *testing.T) {
	now := time.Now()
	if got := WallClock(now).String(); containsMonotonic(got) {
		t.Errorf("WallClock kept the monotonic reading: %s", got)
	}
	base := utc(2025, 1, 1, 0, 0)
	slice := 30 * time.Second
	tests := []struct {
		name string
		next time.Time
		want bool
	}{
		{"normal tick", base.Add(30 * time.Second), false},
		{"late tick within two slices", base.Add(60 * time.Second), false},
		{"wake gap", base.Add(184 * time.Second), true},
		{"clock set back", base.Add(-time.Minute), true},
	}
	for _, tt := range tests {
		if got := ClockJumped(base, tt.next, slice); got != tt.want {
			t.Errorf("%s: ClockJumped = %v, want %v", tt.name, got, tt.want)
		}
	}
	if got := WallElapsed(now, now.Add(time.Hour)); got != time.Hour {
		t.Errorf("WallElapsed = %v", got)
	}
}

func containsMonotonic(s string) bool {
	for i := 0; i+2 < len(s); i++ {
		if s[i:i+3] == "m=+" || s[i:i+3] == "m=-" {
			return true
		}
	}
	return false
}
