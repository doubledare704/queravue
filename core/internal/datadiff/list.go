package datadiff

import (
	"context"
	"fmt"
)

// Diff row kinds as stored in the diff table.
const (
	KindOnlySource = 1
	KindOnlyTarget = 2
	KindChanged    = 3
)

// DiffRow is one differing key.
type DiffRow struct {
	Span uint32
	Key  []byte
	Kind int
}

// ListQuery pages the diff table of one pair in (span, key) order.
type ListQuery struct {
	Pair uint32
	// Kind 0 lists every kind.
	Kind int
	// OnlySpan limits the listing to one range.
	OnlySpan *uint32
	// Key limits the listing to one key.
	Key []byte
	// After is the last row of the previous page.
	After *DiffRow
	Limit int
}

// ListDiff returns up to Limit differing keys.
func (store *Store) ListDiff(ctx context.Context, query ListQuery) ([]DiffRow, error) {
	if query.Limit <= 0 {
		return nil, fmt.Errorf("%w: list limit", ErrInvalid)
	}
	ctx, done, err := store.beginOperation(ctx)
	if err != nil {
		return nil, err
	}
	defer done()
	statement := "SELECT span, key, kind FROM diff_rows WHERE pair=?"
	args := []any{query.Pair}
	if query.Kind != 0 {
		statement += " AND kind=?"
		args = append(args, query.Kind)
	}
	if query.OnlySpan != nil {
		statement += " AND span=?"
		args = append(args, *query.OnlySpan)
	}
	if query.Key != nil {
		statement += " AND key=?"
		args = append(args, query.Key)
	}
	if query.After != nil {
		statement += " AND (span > ? OR (span = ? AND key > ?))"
		args = append(args, query.After.Span, query.After.Span, query.After.Key)
	}
	statement += " ORDER BY span, key LIMIT ?"
	args = append(args, query.Limit)
	rows, err := store.db.QueryContext(ctx, statement, args...)
	if err != nil {
		return nil, spillError(ctx, err)
	}
	defer func() { _ = rows.Close() }()
	var result []DiffRow
	for rows.Next() {
		var row DiffRow
		if err := rows.Scan(&row.Span, &row.Key, &row.Kind); err != nil {
			return nil, spillError(ctx, err)
		}
		result = append(result, row)
	}
	if err := rows.Err(); err != nil {
		return nil, spillError(ctx, err)
	}
	return result, nil
}
