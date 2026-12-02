package schedule

import (
	"sort"
	"time"
)

const (
	searchYears         = 5
	searchDays          = searchYears*366 + 3
	secondsPerDay       = 24 * 60 * 60
	minutesPerDay       = 24 * 60
	probeBackSeconds    = 40 * 3600
	probeForwardSeconds = 64 * 3600
)

// Next returns the first fire strictly after the given instant, in loc, or
// false when none falls within five years. Fire times follow ADR 0030 §5: an
// expression with a restricted hour fires once per wall-clock time (at the end
// of a spring-forward gap, at the first occurrence in a fall-back overlap); an
// every-hour expression fires at every real matching instant.
func (c *Cron) Next(after time.Time, loc *time.Location) (time.Time, bool) {
	if loc == nil {
		loc = time.UTC
	}
	after = WallClock(after)
	local := after.In(loc)
	day := time.Date(local.Year(), local.Month(), local.Day(), 0, 0, 0, 0, time.UTC).AddDate(0, 0, -1)
	for i := 0; i < searchDays; i++ {
		if c.dayMatches(day) {
			if fire, ok := c.firstOnDay(day.Unix(), loc, after); ok {
				return fire.In(loc), true
			}
		}
		day = day.AddDate(0, 0, 1)
	}
	return time.Time{}, false
}

func (c *Cron) dayMatches(day time.Time) bool {
	if c.month&(1<<uint(day.Month())) == 0 {
		return false
	}
	domMatch := c.dom&(1<<uint(day.Day())) != 0
	dowMatch := c.dow&(1<<uint(day.Weekday())) != 0
	if c.domStar || c.dowStar {
		return domMatch && dowMatch
	}
	return domMatch || dowMatch
}

func (c *Cron) everyHour() bool { return c.hour == allHours }

func offsetAt(loc *time.Location, unix int64) int {
	_, offset := time.Unix(unix, 0).In(loc).Zone()
	return offset
}

func (c *Cron) firstOnDay(dayUnix int64, loc *time.Location, after time.Time) (time.Time, bool) {
	offset := offsetAt(loc, dayUnix-probeBackSeconds)
	if offset == offsetAt(loc, dayUnix+probeForwardSeconds) {
		return c.firstOnPlainDay(dayUnix-int64(offset), after)
	}
	return c.firstOnTransitionDay(dayUnix, loc, after)
}

func (c *Cron) firstOnPlainDay(startUnix int64, after time.Time) (time.Time, bool) {
	first := 0
	if elapsed := after.Unix() - startUnix; elapsed > 0 {
		first = int(elapsed / 60)
	}
	for k := first; k < minutesPerDay; k++ {
		hour, minute := k/60, k%60
		if c.hour&(1<<uint(hour)) == 0 {
			k += 59 - minute
			continue
		}
		if c.minute&(1<<uint(minute)) == 0 {
			continue
		}
		if fire := time.Unix(startUnix+int64(k)*60, 0); fire.After(after) {
			return fire, true
		}
	}
	return time.Time{}, false
}

func (c *Cron) firstOnTransitionDay(dayUnix int64, loc *time.Location, after time.Time) (time.Time, bool) {
	var best time.Time
	found := false
	for hour := 0; hour < 24; hour++ {
		if c.hour&(1<<uint(hour)) == 0 {
			continue
		}
		for minute := 0; minute < 60; minute++ {
			if c.minute&(1<<uint(minute)) == 0 {
				continue
			}
			wall := dayUnix + int64(hour*3600+minute*60)
			for _, fire := range c.resolveWall(wall, loc) {
				if fire.After(after) && (!found || fire.Before(best)) {
					best, found = fire, true
				}
			}
		}
	}
	return best, found
}

func (c *Cron) resolveWall(wall int64, loc *time.Location) []time.Time {
	before := offsetAt(loc, wall-secondsPerDay)
	later := offsetAt(loc, wall+secondsPerDay)
	offsets := []int{before}
	if later != before {
		offsets = append(offsets, later)
	}
	var instants []time.Time
	for _, offset := range offsets {
		unix := wall - int64(offset)
		if offsetAt(loc, unix) == offset {
			instants = append(instants, time.Unix(unix, 0))
		}
	}
	sort.Slice(instants, func(i, j int) bool { return instants[i].Before(instants[j]) })
	if c.everyHour() {
		return instants
	}
	if len(instants) > 0 {
		return instants[:1]
	}
	return []time.Time{gapEnd(wall, before, later, loc)}
}

func gapEnd(wall int64, before, later int, loc *time.Location) time.Time {
	widest, narrowest := max(before, later), min(before, later)
	_, end := time.Unix(wall-int64(widest), 0).In(loc).ZoneBounds()
	if end.IsZero() {
		return time.Unix(wall-int64(narrowest), 0)
	}
	return end
}
