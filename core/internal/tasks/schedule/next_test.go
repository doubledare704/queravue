package schedule

import (
	"testing"
	"time"
)

func mustZone(t testing.TB, name string) *time.Location {
	t.Helper()
	loc, err := LoadZone(name)
	if err != nil {
		t.Fatal(err)
	}
	return loc
}

func utc(year int, month time.Month, day, hour, minute int) time.Time {
	return time.Date(year, month, day, hour, minute, 0, 0, time.UTC)
}

type nextCase struct {
	name  string
	zone  string
	expr  string
	from  time.Time
	fires []time.Time
}

func TestNextAcrossTransitions(t *testing.T) {
	tests := []nextCase{
		{"new york fixed time in spring gap fires once at gap end", "America/New_York", "30 2 * * *",
			utc(2025, 3, 8, 5, 0),
			[]time.Time{utc(2025, 3, 8, 7, 30), utc(2025, 3, 9, 7, 0), utc(2025, 3, 10, 6, 30)}},
		{"new york fixed time in fall overlap fires at first occurrence", "America/New_York", "30 1 * * *",
			utc(2025, 11, 1, 6, 0),
			[]time.Time{utc(2025, 11, 2, 5, 30), utc(2025, 11, 3, 6, 30)}},
		{"new york every hour fires at every real instant in overlap", "America/New_York", "0 * * * *",
			utc(2025, 11, 2, 4, 0),
			[]time.Time{utc(2025, 11, 2, 5, 0), utc(2025, 11, 2, 6, 0), utc(2025, 11, 2, 7, 0)}},
		{"new york every hour skips the gap hour", "America/New_York", "0 * * * *",
			utc(2025, 3, 9, 6, 0),
			[]time.Time{utc(2025, 3, 9, 7, 0), utc(2025, 3, 9, 8, 0)}},
		{"kyiv fixed time in spring gap", "Europe/Kyiv", "30 3 * * *",
			utc(2025, 3, 29, 0, 0),
			[]time.Time{utc(2025, 3, 29, 1, 30), utc(2025, 3, 30, 1, 0), utc(2025, 3, 31, 0, 30)}},
		{"kyiv fixed time in fall overlap", "Europe/Kyiv", "30 3 * * *",
			utc(2025, 10, 25, 0, 0),
			[]time.Time{utc(2025, 10, 25, 0, 30), utc(2025, 10, 26, 0, 30), utc(2025, 10, 27, 1, 30)}},
		{"kyiv every minute of the gap hour fires once, then next year", "Europe/Kyiv", "* 3 30 3 *",
			utc(2025, 3, 29, 0, 0),
			[]time.Time{utc(2025, 3, 30, 1, 0), utc(2026, 3, 30, 0, 0)}},
		{"kyiv several gap times dedupe to one fire", "Europe/Kyiv", "0,30 3,4 * * *",
			utc(2025, 3, 30, 0, 0),
			[]time.Time{utc(2025, 3, 30, 1, 0), utc(2025, 3, 30, 1, 30), utc(2025, 3, 31, 0, 0)}},
		{"lord howe thirty minute gap", "Australia/Lord_Howe", "15 2 * * *",
			utc(2025, 10, 3, 0, 0),
			[]time.Time{utc(2025, 10, 3, 15, 45), utc(2025, 10, 4, 15, 30), utc(2025, 10, 5, 15, 15)}},
		{"lord howe thirty minute overlap fixed time", "Australia/Lord_Howe", "45 1 * * *",
			utc(2025, 4, 4, 0, 0),
			[]time.Time{utc(2025, 4, 4, 14, 45), utc(2025, 4, 5, 14, 45), utc(2025, 4, 6, 15, 15)}},
		{"lord howe overlap wildcard hour fires twice for the repeated half hour", "Australia/Lord_Howe", "*/30 * * * *",
			utc(2025, 4, 5, 14, 0),
			[]time.Time{utc(2025, 4, 5, 14, 30), utc(2025, 4, 5, 15, 0), utc(2025, 4, 5, 15, 30)}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			loc := mustZone(t, tt.zone)
			cron := mustCron(t, tt.expr)
			cursor := tt.from
			for i, want := range tt.fires {
				got, ok := cron.Next(cursor, loc)
				if !ok || !got.Equal(want) {
					t.Fatalf("fire %d after %v = %v (ok=%v), want %v", i, cursor, got, ok, want)
				}
				if got.Location() != loc {
					t.Fatalf("fire %d is in %v, want %v", i, got.Location(), loc)
				}
				cursor = got
			}
		})
	}
}

func TestFixedTimeFiresOncePerLocalDayAcrossAYear(t *testing.T) {
	for _, zone := range []string{"Europe/Kyiv", "America/New_York", "Australia/Lord_Howe"} {
		for _, expr := range []string{"30 1 * * *", "30 2 * * *", "0 3 * * *", "15 2 * * *", "45 1 * * *"} {
			loc := mustZone(t, zone)
			cron := mustCron(t, expr)
			cursor := time.Date(2025, 1, 1, 0, 0, 0, 0, loc).Add(-time.Second)
			end := time.Date(2026, 1, 1, 0, 0, 0, 0, loc)
			days := map[string]int{}
			for {
				next, ok := cron.Next(cursor, loc)
				if !ok || !next.Before(end) {
					break
				}
				days[next.Format("2006-01-02")]++
				cursor = next
			}
			if len(days) != 365 {
				t.Errorf("%s %q: fires on %d distinct days, want 365", zone, expr, len(days))
			}
			for day, n := range days {
				if n != 1 {
					t.Errorf("%s %q: %d fires on %s, want 1", zone, expr, n, day)
				}
			}
		}
	}
}

func TestEveryHourCountsRealInstantsAcrossAYear(t *testing.T) {
	loc := mustZone(t, "America/New_York")
	cron := mustCron(t, "0 * * * *")
	start := time.Date(2025, 1, 1, 0, 0, 0, 0, loc).Add(-time.Second)
	end := time.Date(2026, 1, 1, 0, 0, 0, 0, loc)
	count := 0
	for cursor := start; ; count++ {
		next, ok := cron.Next(cursor, loc)
		if !ok || !next.Before(end) {
			break
		}
		cursor = next
	}
	if want := int(end.Sub(start.Add(time.Second)) / time.Hour); count != want {
		t.Errorf("hourly fires = %d, want one per real hour (%d)", count, want)
	}
}

func TestNextDayOfMonthAndWeekdayCombine(t *testing.T) {
	tests := []struct {
		name string
		expr string
		want []time.Time
	}{
		{"both restricted combine with OR", "0 0 13 * 5",
			[]time.Time{utc(2025, 1, 3, 0, 0), utc(2025, 1, 10, 0, 0), utc(2025, 1, 13, 0, 0), utc(2025, 1, 17, 0, 0)}},
		{"star day-of-month keeps weekday only", "0 0 * * 5",
			[]time.Time{utc(2025, 1, 3, 0, 0), utc(2025, 1, 10, 0, 0), utc(2025, 1, 17, 0, 0)}},
		{"star day-of-week keeps day-of-month only", "0 0 13,20 * *",
			[]time.Time{utc(2025, 1, 13, 0, 0), utc(2025, 1, 20, 0, 0), utc(2025, 2, 13, 0, 0)}},
		{"month names and weekday ranges", "30 8 * feb mon-tue",
			[]time.Time{utc(2025, 2, 3, 8, 30), utc(2025, 2, 4, 8, 30), utc(2025, 2, 10, 8, 30)}},
		{"leap day", "0 0 29 2 *", []time.Time{utc(2028, 2, 29, 0, 0), utc(2032, 2, 29, 0, 0)}},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			cron := mustCron(t, tt.expr)
			cursor := utc(2025, 1, 1, 0, 0)
			for i, want := range tt.want {
				got, ok := cron.Next(cursor, time.UTC)
				if !ok || !got.Equal(want) {
					t.Fatalf("fire %d = %v (ok=%v), want %v", i, got, ok, want)
				}
				cursor = got
			}
		})
	}
}

func TestNextNeverMatchesWithinHorizon(t *testing.T) {
	if got, ok := mustCron(t, "0 0 31 4 *").Next(utc(2025, 1, 1, 0, 0), time.UTC); ok {
		t.Errorf("31 April fired at %v", got)
	}
}

func TestNextIsStrictlyAfter(t *testing.T) {
	cron := mustCron(t, "*/5 * * * *")
	exact := utc(2025, 6, 1, 12, 5)
	if got, _ := cron.Next(exact, time.UTC); !got.Equal(utc(2025, 6, 1, 12, 10)) {
		t.Errorf("Next(exact fire) = %v", got)
	}
	if got, _ := cron.Next(exact.Add(-time.Nanosecond), time.UTC); !got.Equal(exact) {
		t.Errorf("Next(just before fire) = %v", got)
	}
}

func TestNextMatchesBruteForceInUTC(t *testing.T) {
	exprs := []string{"*/7 3-5 * * *", "0 0 1,15 * *", "59 23 * * 6", "5 4 * jun *", "*/20 */6 10-12 * 1", "0 12 29-31 * *"}
	starts := []time.Time{utc(2025, 1, 1, 0, 0), utc(2025, 5, 31, 23, 59), utc(2025, 12, 31, 12, 30)}
	for _, expr := range exprs {
		cron := mustCron(t, expr)
		for _, start := range starts {
			cursor := start
			for i := 0; i < 20; i++ {
				got, ok := cron.Next(cursor, time.UTC)
				want := bruteForceNext(cron, cursor)
				if !ok || !got.Equal(want) {
					t.Fatalf("%q after %v = %v (ok=%v), brute force %v", expr, cursor, got, ok, want)
				}
				cursor = got
			}
		}
	}
}

func bruteForceNext(c *Cron, after time.Time) time.Time {
	candidate := after.Truncate(time.Minute).Add(time.Minute)
	for {
		if c.minute&(1<<uint(candidate.Minute())) != 0 &&
			c.hour&(1<<uint(candidate.Hour())) != 0 &&
			c.dayMatches(time.Date(candidate.Year(), candidate.Month(), candidate.Day(), 0, 0, 0, 0, time.UTC)) {
			return candidate
		}
		candidate = candidate.Add(time.Minute)
	}
}
