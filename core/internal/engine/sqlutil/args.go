// Package sqlutil provides shared helpers for SQL database engines.
package sqlutil

import (
	"fmt"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// ToArgs converts bind parameters to standard driver arguments.
func ToArgs(vals []engine.Value) ([]any, error) {
	return AppendArgs(make([]any, 0, len(vals)), vals)
}

// AppendArgs converts vals to standard driver arguments and appends them to dst.
func AppendArgs(dst []any, vals []engine.Value) ([]any, error) {
	return AppendArgsWithTime(dst, vals, nil)
}

// ToArgsWithTime converts bind parameters, transforming VTimestamptz values via formatTime when non-nil.
func ToArgsWithTime(vals []engine.Value, formatTime func(time.Time) any) ([]any, error) {
	return AppendArgsWithTime(make([]any, 0, len(vals)), vals, formatTime)
}

// AppendArgsWithTime appends converted bind parameters to dst, transforming VTimestamptz via formatTime when non-nil.
func AppendArgsWithTime(dst []any, vals []engine.Value, formatTime func(time.Time) any) ([]any, error) {
	for i, v := range vals {
		switch v.Kind {
		case engine.VNull:
			dst = append(dst, nil)
		case engine.VBool:
			dst = append(dst, v.Bool)
		case engine.VInt:
			dst = append(dst, v.Int)
		case engine.VFloat:
			dst = append(dst, v.Float)
		case engine.VDecimal, engine.VText, engine.VJSON, engine.VUUID:
			dst = append(dst, v.Str)
		case engine.VBytes:
			dst = append(dst, v.Bytes)
		case engine.VTimestamptz:
			if formatTime != nil {
				dst = append(dst, formatTime(v.Time))
			} else {
				dst = append(dst, v.Time)
			}
		default:
			return nil, fmt.Errorf("parameter %d: unsupported type", i+1)
		}
	}
	return dst, nil
}
