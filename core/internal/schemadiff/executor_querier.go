package schemadiff

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"reflect"
	"strconv"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const maxCatalogRows = 2_000_000

var errCatalogTooLarge = errors.New("schemadiff: catalog query returned too many rows")

// FromExecutor adapts an engine connection. Catalog rows are metadata, so each query is read fully into memory under maxCatalogRows.
func FromExecutor(ex engine.Executor) Querier { return executorQuerier{ex} }

type executorQuerier struct{ ex engine.Executor }

type collectSink struct{ rows [][]engine.Value }

func (*collectSink) Columns([]engine.Column) error { return nil }

func (s *collectSink) Batch(batch [][]engine.Value) error {
	for _, row := range batch {
		if len(s.rows) >= maxCatalogRows {
			return errCatalogTooLarge
		}
		cp := make([]engine.Value, len(row))
		copy(cp, row)
		for i := range cp {
			cp[i].Bytes = append([]byte(nil), cp[i].Bytes...)
		}
		s.rows = append(s.rows, cp)
	}
	return nil
}

func (q executorQuerier) Query(ctx context.Context, query string, args ...any) (Rows, error) {
	params := make([]engine.Value, len(args))
	for i, a := range args {
		s, ok := a.(string)
		if !ok {
			return nil, fmt.Errorf("schemadiff: unsupported catalog argument %T", a)
		}
		params[i] = engine.Text(s)
	}
	sink := &collectSink{}
	if _, err := q.ex.Execute(ctx, engine.Statement{SQL: query, Params: params}, sink); err != nil {
		return nil, err
	}
	return &memRows{rows: sink.rows, at: -1}, nil
}

type memRows struct {
	rows [][]engine.Value
	at   int
}

func (r *memRows) Next() bool { r.at++; return r.at < len(r.rows) }
func (r *memRows) Err() error { return nil }
func (r *memRows) Close()     {}
func (r *memRows) Scan(dest ...any) error {
	row := r.rows[r.at]
	if len(dest) != len(row) {
		return fmt.Errorf("schemadiff: scan: %d destinations for %d columns", len(dest), len(row))
	}
	for i, d := range dest {
		if err := assign(d, goValue(row[i])); err != nil {
			return fmt.Errorf("schemadiff: scan column %d: %w", i, err)
		}
	}
	return nil
}

func goValue(v engine.Value) any {
	switch v.Kind {
	case engine.VNull:
		return nil
	case engine.VBool:
		return v.Bool
	case engine.VInt:
		return v.Int
	case engine.VFloat:
		return v.Float
	case engine.VBytes:
		return v.Bytes
	case engine.VTimestamptz:
		return v.Time
	default:
		return v.Str
	}
}

func assign(dest, v any) error {
	if s, ok := dest.(sql.Scanner); ok {
		if err := s.Scan(v); err != nil {
			return fmt.Errorf("scan: %w", err)
		}
		return nil
	}
	ptr := reflect.ValueOf(dest)
	if ptr.Kind() != reflect.Pointer || ptr.IsNil() {
		return fmt.Errorf("destination %T is not a pointer", dest)
	}
	if v == nil {
		return fmt.Errorf("NULL into %T", dest)
	}
	el := ptr.Elem()
	switch el.Kind() {
	case reflect.String:
		el.SetString(asString(v))
	case reflect.Bool:
		b, err := asBool(v)
		if err != nil {
			return err
		}
		el.SetBool(b)
	case reflect.Int, reflect.Int8, reflect.Int16, reflect.Int32, reflect.Int64:
		n, err := asInt(v)
		if err != nil {
			return err
		}
		el.SetInt(n)
	case reflect.Uint, reflect.Uint8, reflect.Uint16, reflect.Uint32, reflect.Uint64:
		n, err := asInt(v)
		if err != nil || n < 0 {
			return fmt.Errorf("%v does not fit %T", v, dest)
		}
		el.SetUint(uint64(n))
	default:
		return fmt.Errorf("unsupported destination %T", dest)
	}
	return nil
}

func asString(v any) string {
	switch x := v.(type) {
	case string:
		return x
	case []byte:
		return string(x)
	}
	return fmt.Sprint(v)
}

func asInt(v any) (int64, error) {
	switch x := v.(type) {
	case int64:
		return x, nil
	case bool:
		if x {
			return 1, nil
		}
		return 0, nil
	case float64:
		return int64(x), nil
	}
	n, err := strconv.ParseInt(asString(v), 10, 64)
	if err != nil {
		return 0, fmt.Errorf("parse integer: %w", err)
	}
	return n, nil
}

func asBool(v any) (bool, error) {
	if b, ok := v.(bool); ok {
		return b, nil
	}
	if s, ok := v.(string); ok {
		if s == "true" || s == "t" {
			return true, nil
		}
		if s == "false" || s == "f" {
			return false, nil
		}
	}
	n, err := asInt(v)
	return n != 0, err
}
