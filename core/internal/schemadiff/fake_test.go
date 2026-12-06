package schemadiff

import (
	"context"
	"database/sql"
	"fmt"
)

type fakeQuerier struct {
	results map[string][][]any
	queries []string
	args    map[string]int
}

func (f *fakeQuerier) Query(_ context.Context, query string, args ...any) (Rows, error) {
	f.queries = append(f.queries, query)
	if f.args == nil {
		f.args = map[string]int{}
	}
	f.args[query] = len(args)
	return &fakeRows{rows: f.results[query], at: -1}, nil
}

type fakeRows struct {
	rows [][]any
	at   int
}

func (r *fakeRows) Next() bool { r.at++; return r.at < len(r.rows) }
func (r *fakeRows) Err() error { return nil }
func (r *fakeRows) Close()     {}

func (r *fakeRows) Scan(dest ...any) error {
	row := r.rows[r.at]
	if len(row) != len(dest) {
		return fmt.Errorf("row has %d values for %d destinations", len(row), len(dest))
	}
	for i, d := range dest {
		switch p := d.(type) {
		case *string:
			*p = row[i].(string)
		case *int64:
			*p = int64(row[i].(int))
		case *bool:
			*p = row[i].(bool)
		case *sql.NullString:
			if row[i] == nil {
				*p = sql.NullString{}
			} else {
				*p = sql.NullString{String: row[i].(string), Valid: true}
			}
		default:
			return fmt.Errorf("unsupported destination %T", d)
		}
	}
	return nil
}
