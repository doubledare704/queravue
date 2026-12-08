package datacompare

import (
	"context"
	"fmt"
	"slices"
	"time"

	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const keysPerLookup = 100

type sqlSide struct {
	Endpoint
	executor engine.Executor
	names    []string
	encoders []datadiff.Encoding
	keyIndex []int
	keyCodes []datadiff.Encoding
	keyNames []string
	keyKinds []engine.ValueKind
}

type sqlPair struct {
	resolved datadiff.Pair
	sides    [2]sqlSide
	tolerant bool
}

func newSQLPair(ctx context.Context, spec *pb.TablePair, source, target Endpoint) (Pair, error) {
	var tables [2]datadiff.Table
	for i, endpoint := range []Endpoint{source, target} {
		table, err := describe(ctx, endpoint)
		if err != nil {
			return nil, err
		}
		tables[i] = table
	}
	resolved, err := datadiff.ResolvePair(spec, source.EngineID, target.EngineID, tables[datadiff.Source], tables[datadiff.Target])
	if err != nil {
		return nil, err
	}
	if err := validateKeys(resolved, source.EngineID, target.EngineID); err != nil {
		return nil, err
	}
	pair := &sqlPair{resolved: resolved}
	for i, endpoint := range []Endpoint{source, target} {
		executor, ok := engine.As[engine.Executor](endpoint.Conn)
		if !ok {
			return nil, fmt.Errorf("%w: engine cannot run queries", errUnsupported)
		}
		pair.sides[i] = newSQLSide(endpoint, executor, resolved, datadiff.Side(i))
	}
	for _, column := range resolved.Columns {
		pair.tolerant = pair.tolerant || column.Tolerance != 0
	}
	return pair, nil
}

func validateKeys(resolved datadiff.Pair, sourceEngine, targetEngine string) error {
	for _, key := range resolved.Key {
		kind := key.Encodings[datadiff.Source].Kind
		if kind == engine.VFloat {
			return fmt.Errorf("%w: float key column %q", datadiff.ErrTypesNotComparable, key.Source)
		}
		if sourceEngine != targetEngine && kind != engine.VInt {
			return fmt.Errorf("%w: ranges across engines follow integer keys only, key column %q", datadiff.ErrTypesNotComparable, key.Source)
		}
	}
	return nil
}

func newSQLSide(endpoint Endpoint, executor engine.Executor, resolved datadiff.Pair, side datadiff.Side) sqlSide {
	result := sqlSide{Endpoint: endpoint, executor: executor}
	name := func(column datadiff.ColumnPair) string {
		if side == datadiff.Source {
			return column.Source
		}
		return column.Target
	}
	for _, column := range resolved.Columns {
		result.names = append(result.names, name(column))
		result.encoders = append(result.encoders, column.Encodings[side])
	}
	for _, key := range resolved.Key {
		keyName := name(key)
		result.keyNames = append(result.keyNames, keyName)
		result.keyIndex = append(result.keyIndex, slices.Index(result.names, keyName))
		result.keyKinds = append(result.keyKinds, key.Encodings[side].Kind)
		result.keyCodes = append(result.keyCodes, key.Encodings[side])
	}
	return result
}

func describe(ctx context.Context, endpoint Endpoint) (datadiff.Table, error) {
	inspector, ok := engine.As[engine.SchemaInspector](endpoint.Conn)
	if !ok {
		return datadiff.Table{}, fmt.Errorf("%w: engine cannot describe tables", errUnsupported)
	}
	ref := endpoint.Table
	ctx, finish, err := endpoint.Begin(ctx)
	if err != nil {
		return datadiff.Table{}, err
	}
	defer finish()
	details, err := inspector.DescribeTable(ctx, ref.GetDatabase(), ref.GetSchema(), ref.GetTable())
	if err != nil || len(details.Columns) == 0 {
		return datadiff.Table{}, fmt.Errorf("%w: cannot read table %q", datadiff.ErrInvalid, ref.GetTable())
	}
	table := datadiff.Table{Columns: details.Columns}
	if manager, ok := engine.As[engine.IndexManager](endpoint.Conn); ok {
		if table.Indexes, err = manager.ListIndexes(ctx, ref.GetDatabase(), ref.GetSchema(), ref.GetTable()); err != nil {
			return datadiff.Table{}, fmt.Errorf("%w: cannot read indexes of %q", datadiff.ErrInvalid, ref.GetTable())
		}
		return table, nil
	}
	for _, index := range details.Indexes {
		spec := engine.IndexSpec{Name: index.Name, Unique: index.IsUnique || index.IsPrimary}
		for _, column := range index.Columns {
			spec.Keys = append(spec.Keys, engine.IndexKey{Name: column})
		}
		table.Indexes = append(table.Indexes, engine.IndexInfo{Spec: spec, IsPrimary: index.IsPrimary})
	}
	return table, nil
}

func (p *sqlPair) Coverage() Coverage {
	return Coverage{
		ColumnsCompared: uint32(len(p.resolved.Columns)), //nolint:gosec // a table has far fewer than 2^32 columns
		ColumnsTotal:    uint32(p.resolved.ColumnsTotal), //nolint:gosec // a table has far fewer than 2^32 columns
		Warnings:        p.resolved.Warnings, Tolerant: p.tolerant,
	}
}

func (p *sqlPair) EncodeKey(texts []string) ([]byte, error) {
	s := &p.sides[datadiff.Source]
	values, err := s.keyValues(texts)
	if err != nil {
		return nil, err
	}
	return datadiff.EncodeKey(values, s.keyCodes)
}

func (p *sqlPair) Differing(source, target Row) (sourceNames, targetNames []string) {
	for i, column := range p.resolved.Columns {
		same, err := column.Equal(source.Values[i], target.Values[i])
		if err != nil || !same {
			sourceNames = append(sourceNames, column.Source)
			targetNames = append(targetNames, column.Target)
		}
	}
	return sourceNames, targetNames
}

func (p *sqlPair) Open(ctx context.Context) (func(), error) {
	var ended []func()
	end := func() {
		for _, fn := range ended {
			fn()
		}
	}
	for i := range p.sides {
		fn, err := p.sides[i].beginReadOnly(ctx)
		if err != nil {
			end()
			return nil, err
		}
		ended = append(ended, fn)
	}
	return end, nil
}

func (s *sqlSide) beginReadOnly(ctx context.Context) (func(), error) {
	var begin string
	switch s.Dialect.ID() {
	case "postgres":
		begin = "BEGIN READ ONLY"
	case "mysql":
		begin = "START TRANSACTION READ ONLY"
	}
	if !s.Production || begin == "" {
		return func() {}, nil
	}
	if err := s.run(ctx, begin, nil, discard{}); err != nil {
		return nil, err
	}
	return func() {
		cleanup, cancel := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
		defer cancel()
		_ = s.run(cleanup, "ROLLBACK", nil, discard{})
	}, nil
}

func (s *sqlSide) run(ctx context.Context, sql string, params []engine.Value, sink engine.RowSink) error {
	ctx, finish, err := s.Begin(ctx)
	if err != nil {
		return err
	}
	defer finish()
	_, err = s.executor.Execute(ctx, engine.Statement{SQL: sql, Params: params}, sink)
	return err
}

type discard struct{}

func (discard) Columns([]engine.Column) error { return nil }
func (discard) Batch([][]engine.Value) error  { return nil }

func (p *sqlPair) Scan(ctx context.Context, side datadiff.Side, after, upTo []string, limit uint64, emit func([]datadiff.Entry) error) error {
	s := &p.sides[side]
	lower, err := s.keyValues(after)
	if err != nil {
		return err
	}
	upper, err := s.keyValues(upTo)
	if err != nil {
		return err
	}
	sql, params := s.selectRows(lower, upper, limit)
	return s.run(ctx, sql, params, &entrySink{side: s, ctx: ctx, emit: emit})
}

func (s *sqlSide) keyValues(texts []string) ([]engine.Value, error) {
	if texts == nil {
		return nil, nil
	}
	if len(texts) != len(s.keyKinds) {
		return nil, datadiff.ErrKeyMissing
	}
	values := make([]engine.Value, len(texts))
	for i, text := range texts {
		value, err := datadiff.ParseKeyValue(text, s.keyKinds[i])
		if err != nil {
			return nil, fmt.Errorf("%w: key text", datadiff.ErrInvalid)
		}
		values[i] = value
	}
	return values, nil
}

func (s *sqlSide) encodeKey(row []engine.Value) ([]byte, error) {
	values := make([]engine.Value, len(s.keyIndex))
	for i, index := range s.keyIndex {
		values[i] = row[index]
	}
	return datadiff.EncodeKey(values, s.keyCodes)
}

type entrySink struct {
	side *sqlSide
	ctx  context.Context
	emit func([]datadiff.Entry) error
}

func (*entrySink) Columns([]engine.Column) error { return nil }

func (e *entrySink) Batch(rows [][]engine.Value) error {
	entries := make([]datadiff.Entry, len(rows))
	for i, row := range rows {
		key, err := e.side.encodeKey(row)
		if err != nil {
			return err
		}
		hash, err := datadiff.HashRow(row, e.side.encoders)
		if err != nil {
			return err
		}
		entries[i] = datadiff.Entry{Key: key, Hash: hash}
	}
	if err := e.emit(entries); err != nil {
		return err
	}
	return e.side.Throttle.Wait(e.ctx, len(rows))
}

func (p *sqlPair) Rows(ctx context.Context, side datadiff.Side, keys [][]string) (map[string]Row, error) {
	s := &p.sides[side]
	result := make(map[string]Row, len(keys))
	for batch := range slices.Chunk(keys, keysPerLookup) {
		var values [][]engine.Value
		for _, key := range batch {
			parsed, err := s.keyValues(key)
			if err != nil {
				return nil, err
			}
			values = append(values, parsed)
		}
		sql, params := s.selectKeys(values)
		sink := &rowSink{side: s, ctx: ctx, rows: result}
		if err := s.run(ctx, sql, params, sink); err != nil {
			return nil, err
		}
		if sink.err != nil {
			return nil, sink.err
		}
	}
	return result, nil
}

type rowSink struct {
	ctx  context.Context
	side *sqlSide
	rows map[string]Row
	err  error
}

func (*rowSink) Columns([]engine.Column) error { return nil }

func (r *rowSink) Batch(batch [][]engine.Value) error {
	for _, row := range batch {
		key, err := r.side.encodeKey(row)
		var text []string
		if err == nil {
			text, err = datadiff.KeyText(key)
		}
		if err != nil {
			r.err = err
			return err
		}
		copied := make([]engine.Value, len(row))
		for i, value := range row {
			copied[i] = cloneValue(value)
		}
		r.rows[KeyID(text)] = Row{Names: r.side.names, Values: copied}
	}
	return r.side.Throttle.Wait(r.ctx, len(batch))
}
