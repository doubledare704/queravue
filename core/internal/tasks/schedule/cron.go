package schedule

import (
	"fmt"
	"strconv"
	"strings"
)

const allHours = 1<<24 - 1

// Cron is a parsed five-field expression. Evaluate it with Next.
type Cron struct {
	minute  uint64
	hour    uint64
	dom     uint64
	month   uint64
	dow     uint64
	domStar bool
	dowStar bool
}

// ParseError names the offending field so the editor can point at it.
type ParseError struct {
	Field    string
	Position int
	Message  string
}

func (e *ParseError) Error() string {
	if e.Position == 0 {
		return "cron: " + e.Message
	}
	return fmt.Sprintf("cron field %d (%s): %s", e.Position, e.Field, e.Message)
}

type fieldSpec struct {
	name  string
	min   int
	max   int
	names map[string]int
}

var monthNames = map[string]int{
	"jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6,
	"jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
}

var weekdayNames = map[string]int{
	"sun": 0, "mon": 1, "tue": 2, "wed": 3, "thu": 4, "fri": 5, "sat": 6,
}

var fieldSpecs = [5]fieldSpec{
	{"minute", 0, 59, nil},
	{"hour", 0, 23, nil},
	{"day-of-month", 1, 31, nil},
	{"month", 1, 12, monthNames},
	{"day-of-week", 0, 7, weekdayNames},
}

var macros = map[string]string{
	"@hourly":   "0 * * * *",
	"@daily":    "0 0 * * *",
	"@midnight": "0 0 * * *",
	"@weekly":   "0 0 * * 0",
	"@monthly":  "0 0 1 * *",
	"@yearly":   "0 0 1 1 *",
	"@annually": "0 0 1 1 *",
}

// ParseCron parses five fields or one of @hourly @daily @weekly @monthly
// (plus @midnight, @yearly, @annually).
func ParseCron(expr string) (*Cron, error) {
	expr = strings.TrimSpace(expr)
	if strings.HasPrefix(expr, "@") {
		expanded, ok := macros[strings.ToLower(expr)]
		if !ok {
			return nil, &ParseError{Message: fmt.Sprintf("unknown macro %q", expr)}
		}
		expr = expanded
	}
	fields := strings.Fields(expr)
	if len(fields) != 5 {
		return nil, &ParseError{Message: fmt.Sprintf("expected 5 fields, got %d", len(fields))}
	}
	var masks [5]uint64
	for i, text := range fields {
		mask, err := parseField(text, fieldSpecs[i])
		if err != nil {
			return nil, &ParseError{Field: fieldSpecs[i].name, Position: i + 1, Message: err.Error()}
		}
		masks[i] = mask
	}
	if masks[4]&(1<<7) != 0 {
		masks[4] = masks[4]&^(1<<7) | 1
	}
	return &Cron{
		minute:  masks[0],
		hour:    masks[1],
		dom:     masks[2],
		month:   masks[3],
		dow:     masks[4],
		domStar: strings.HasPrefix(fields[2], "*"),
		dowStar: strings.HasPrefix(fields[4], "*"),
	}, nil
}

func parseField(text string, spec fieldSpec) (uint64, error) {
	var mask uint64
	for _, part := range strings.Split(text, ",") {
		if part == "" {
			return 0, fmt.Errorf("empty list item in %q", text)
		}
		partMask, err := parsePart(part, spec)
		if err != nil {
			return 0, err
		}
		mask |= partMask
	}
	return mask, nil
}

func parsePart(part string, spec fieldSpec) (uint64, error) {
	rangeText, stepText, hasStep := strings.Cut(part, "/")
	step := 1
	if hasStep {
		n, ok := parseNumber(stepText)
		if !ok || n < 1 {
			return 0, fmt.Errorf("invalid step %q", stepText)
		}
		step = n
	}
	lo, hi := spec.min, spec.max
	if rangeText != "*" {
		loText, hiText, isRange := strings.Cut(rangeText, "-")
		var err error
		if lo, err = parseValue(loText, spec); err != nil {
			return 0, err
		}
		switch {
		case isRange:
			if hi, err = parseValue(hiText, spec); err != nil {
				return 0, err
			}
			if lo > hi {
				return 0, fmt.Errorf("range %q runs backwards", rangeText)
			}
		case !hasStep:
			hi = lo
		}
	}
	var mask uint64
	for v := lo; v <= hi; v += step {
		mask |= 1 << uint(v)
	}
	return mask, nil
}

func parseValue(text string, spec fieldSpec) (int, error) {
	n, ok := parseNumber(text)
	if !ok {
		named, found := spec.names[strings.ToLower(text)]
		if !found {
			return 0, fmt.Errorf("invalid value %q", text)
		}
		n = named
	}
	if n < spec.min || n > spec.max {
		return 0, fmt.Errorf("value %d out of range %d-%d", n, spec.min, spec.max)
	}
	return n, nil
}

func parseNumber(text string) (int, bool) {
	if text == "" || len(text) > 4 {
		return 0, false
	}
	for _, r := range text {
		if r < '0' || r > '9' {
			return 0, false
		}
	}
	n, err := strconv.Atoi(text)
	return n, err == nil
}
