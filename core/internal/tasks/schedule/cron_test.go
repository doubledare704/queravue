package schedule

import (
	"errors"
	"strings"
	"testing"
	"time"
)

func mustCron(t testing.TB, expr string) *Cron {
	t.Helper()
	c, err := ParseCron(expr)
	if err != nil {
		t.Fatal(err)
	}
	return c
}

func TestParseCronAccepts(t *testing.T) {
	for _, expr := range []string{
		"* * * * *", "*/15 * * * *", "0 9-17 * * mon-fri", "0,30 8 1,15 JAN,jul *",
		"5/10 * * * *", "0 0 * * 7", "0 0 * * 5-7", "@hourly", "@Daily", "@weekly", "@monthly",
		"  0   0  *  *  *  ",
	} {
		if _, err := ParseCron(expr); err != nil {
			t.Errorf("ParseCron(%q): %v", expr, err)
		}
	}
}

func TestParseCronErrorsNameFieldAndPosition(t *testing.T) {
	tests := []struct {
		expr     string
		field    string
		position int
		contains string
	}{
		{"60 * * * *", "minute", 1, "out of range 0-59"},
		{"* 24 * * *", "hour", 2, "out of range 0-23"},
		{"* * 0 * *", "day-of-month", 3, "out of range 1-31"},
		{"* * * 13 *", "month", 4, "out of range 1-12"},
		{"* * * * 8", "day-of-week", 5, "out of range 0-7"},
		{"* * * foo *", "month", 4, `invalid value "foo"`},
		{"*/0 * * * *", "minute", 1, "invalid step"},
		{"*/x * * * *", "minute", 1, "invalid step"},
		{"5-1 * * * *", "minute", 1, "backwards"},
		{"1,,2 * * * *", "minute", 1, "empty list item"},
		{"1- * * * *", "minute", 1, "invalid value"},
		{"* * * * mon-xyz", "day-of-week", 5, "invalid value"},
		{"99999999999999999999 * * * *", "minute", 1, "invalid value"},
		{"* * * *", "", 0, "expected 5 fields, got 4"},
		{"", "", 0, "expected 5 fields, got 0"},
		{"@reboot", "", 0, "unknown macro"},
	}
	for _, tt := range tests {
		_, err := ParseCron(tt.expr)
		var perr *ParseError
		if !errors.As(err, &perr) {
			t.Errorf("ParseCron(%q) error = %v, want *ParseError", tt.expr, err)
			continue
		}
		if perr.Field != tt.field || perr.Position != tt.position || !strings.Contains(perr.Message, tt.contains) {
			t.Errorf("ParseCron(%q) = %+v, want field %q position %d containing %q", tt.expr, perr, tt.field, tt.position, tt.contains)
		}
	}
}

func TestParseCronSundayAliases(t *testing.T) {
	for _, expr := range []string{"0 0 * * 0", "0 0 * * 7", "0 0 * * sun"} {
		if c := mustCron(t, expr); c.dow != 1 {
			t.Errorf("%q dow mask = %b, want 1", expr, c.dow)
		}
	}
}

func TestMacrosMatchExpansion(t *testing.T) {
	for macro, expr := range map[string]string{
		"@hourly": "0 * * * *", "@daily": "0 0 * * *", "@weekly": "0 0 * * 0", "@monthly": "0 0 1 * *",
	} {
		a, b := mustCron(t, macro), mustCron(t, expr)
		cursor := time.Date(2025, 3, 5, 10, 17, 0, 0, time.UTC)
		for i := 0; i < 5; i++ {
			na, _ := a.Next(cursor, time.UTC)
			nb, _ := b.Next(cursor, time.UTC)
			if !na.Equal(nb) {
				t.Fatalf("%s != %s: %v vs %v", macro, expr, na, nb)
			}
			cursor = na
		}
	}
}

func FuzzParseCron(f *testing.F) {
	for _, seed := range []string{
		"* * * * *", "*/5 0-6 1,15 * mon-fri", "@daily", "0 0 29 2 *", "0 0 31 4 *",
		"99 * * * *", ",,,", "*/0 * * * *", "1-2-3 * * * *", "\x00 * * * *", "0 2 * * *", "30 2 * * *",
	} {
		f.Add(seed)
	}
	zones := []*time.Location{time.UTC, mustZone(f, "America/New_York"), mustZone(f, "Australia/Lord_Howe")}
	base := time.Date(2025, 3, 8, 12, 0, 0, 0, time.UTC)
	f.Fuzz(func(t *testing.T, expr string) {
		c, err := ParseCron(expr)
		if err != nil {
			var perr *ParseError
			if !errors.As(err, &perr) {
				t.Fatalf("error %v is not a *ParseError", err)
			}
			return
		}
		for _, loc := range zones {
			next, ok := c.Next(base, loc)
			if ok && (!next.After(base) || next.After(base.AddDate(searchYears, 0, 4))) {
				t.Fatalf("%q in %s: next %v outside (base, base+5y]", expr, loc, next)
			}
		}
	})
}
