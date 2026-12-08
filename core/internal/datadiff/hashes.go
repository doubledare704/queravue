package datadiff

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strings"
)

// DiffEntry is a differing row together with the hashes recorded during the diff.
type DiffEntry struct {
	Span       uint32
	Key        []byte
	Kind       int
	SourceHash RowHash
	TargetHash RowHash
	HasSource  bool
	HasTarget  bool
}

const appliedSchema = `
CREATE TABLE IF NOT EXISTS applied_rows (
	pair INTEGER, direction INTEGER, key BLOB,
	PRIMARY KEY (pair, direction, key)
) WITHOUT ROWID;`

// ListDiffWithHashes pages differing keys together with their stored source and target hashes.
func (store *Store) ListDiffWithHashes(ctx context.Context, query ListQuery) ([]DiffEntry, error) {
	if query.Limit <= 0 {
		return nil, fmt.Errorf("%w: list limit", ErrInvalid)
	}
	ctx, done, err := store.beginOperation(ctx)
	if err != nil {
		return nil, err
	}
	defer done()
	statement := `SELECT d.span, d.key, d.kind, s.hash, t.hash
FROM diff_rows d
LEFT JOIN source_rows s ON s.pair=d.pair AND s.span=d.span AND s.key=d.key
LEFT JOIN target_rows t ON t.pair=d.pair AND t.span=d.span AND t.key=d.key
WHERE d.pair=?`
	args := []any{query.Pair}
	if query.Kind != 0 {
		statement += " AND d.kind=?"
		args = append(args, query.Kind)
	}
	if query.OnlySpan != nil {
		statement += " AND d.span=?"
		args = append(args, *query.OnlySpan)
	}
	if query.Key != nil {
		statement += " AND d.key=?"
		args = append(args, query.Key)
	}
	if query.After != nil {
		statement += " AND (d.span > ? OR (d.span = ? AND d.key > ?))"
		args = append(args, query.After.Span, query.After.Span, query.After.Key)
	}
	statement += " ORDER BY d.span, d.key LIMIT ?"
	args = append(args, query.Limit)
	rows, err := store.db.QueryContext(ctx, statement, args...)
	if err != nil {
		return nil, spillError(ctx, err)
	}
	defer func() { _ = rows.Close() }()
	var out []DiffEntry
	for rows.Next() {
		entry, err := scanDiffEntry(rows)
		if err != nil {
			return nil, spillError(ctx, err)
		}
		out = append(out, entry)
	}
	if err := rows.Err(); err != nil {
		return nil, spillError(ctx, err)
	}
	return out, nil
}

// LookupDiffEntry returns the diff entry and hashes for one explicit key.
func (store *Store) LookupDiffEntry(ctx context.Context, pair uint32, key []byte) (DiffEntry, bool, error) {
	ctx, done, err := store.beginOperation(ctx)
	if err != nil {
		return DiffEntry{}, false, err
	}
	defer done()
	row := store.db.QueryRowContext(ctx, `SELECT d.span, d.key, d.kind, s.hash, t.hash
FROM diff_rows d
LEFT JOIN source_rows s ON s.pair=d.pair AND s.span=d.span AND s.key=d.key
LEFT JOIN target_rows t ON t.pair=d.pair AND t.span=d.span AND t.key=d.key
WHERE d.pair=? AND d.key=?
LIMIT 1`, pair, key)
	entry, err := scanDiffEntry(row)
	if errors.Is(err, sql.ErrNoRows) {
		return DiffEntry{}, false, nil
	}
	if err != nil {
		return DiffEntry{}, false, spillError(ctx, err)
	}
	return entry, true, nil
}

type diffScanner interface {
	Scan(dest ...any) error
}

func scanDiffEntry(sc diffScanner) (DiffEntry, error) {
	var entry DiffEntry
	var srcHash, dstHash []byte
	if err := sc.Scan(&entry.Span, &entry.Key, &entry.Kind, &srcHash, &dstHash); err != nil {
		return DiffEntry{}, err
	}
	if len(srcHash) == len(entry.SourceHash) {
		copy(entry.SourceHash[:], srcHash)
		entry.HasSource = true
	}
	if len(dstHash) == len(entry.TargetHash) {
		copy(entry.TargetHash[:], dstHash)
		entry.HasTarget = true
	}
	return entry, nil
}

// MarkApplied records keys committed in direction so a resumed ApplySync skips them.
func (store *Store) MarkApplied(ctx context.Context, pair uint32, direction int, keys [][]byte) error {
	if len(keys) == 0 {
		return nil
	}
	ctx, done, err := store.beginOperation(ctx)
	if err != nil {
		return err
	}
	defer done()
	tx, err := store.db.BeginTx(ctx, nil)
	if err != nil {
		return spillError(ctx, err)
	}
	defer func() { _ = tx.Rollback() }()
	if _, err := tx.ExecContext(ctx, appliedSchema); err != nil {
		return spillError(ctx, err)
	}
	stmt, err := tx.PrepareContext(ctx, "INSERT OR IGNORE INTO applied_rows (pair, direction, key) VALUES (?, ?, ?)")
	if err != nil {
		return spillError(ctx, err)
	}
	defer func() { _ = stmt.Close() }()
	for _, k := range keys {
		if _, err := stmt.ExecContext(ctx, pair, direction, k); err != nil {
			return spillError(ctx, err)
		}
	}
	if err := tx.Commit(); err != nil {
		return spillError(ctx, err)
	}
	return nil
}

// AppliedSet returns the subset of keys already recorded as applied for pair and direction.
func (store *Store) AppliedSet(ctx context.Context, pair uint32, direction int, keys [][]byte) (map[string]bool, error) {
	out := make(map[string]bool)
	if len(keys) == 0 {
		return out, nil
	}
	ctx, done, err := store.beginOperation(ctx)
	if err != nil {
		return nil, err
	}
	defer done()
	if _, err := store.db.ExecContext(ctx, appliedSchema); err != nil {
		return nil, spillError(ctx, err)
	}
	const chunk = 500
	for start := 0; start < len(keys); start += chunk {
		batch := keys[start:min(start+chunk, len(keys))]
		placeholders := strings.Repeat("?,", len(batch))
		placeholders = placeholders[:len(placeholders)-1]
		args := make([]any, 0, 2+len(batch))
		args = append(args, pair, direction)
		for _, k := range batch {
			args = append(args, k)
		}
		rows, err := store.db.QueryContext(ctx,
			"SELECT key FROM applied_rows WHERE pair=? AND direction=? AND key IN ("+placeholders+")", //nolint:gosec // placeholders are static '?' tokens
			args...,
		)
		if err != nil {
			return nil, spillError(ctx, err)
		}
		for rows.Next() {
			var k []byte
			if err := rows.Scan(&k); err != nil {
				_ = rows.Close()
				return nil, spillError(ctx, err)
			}
			out[string(k)] = true
		}
		if err := rows.Err(); err != nil {
			_ = rows.Close()
			return nil, spillError(ctx, err)
		}
		_ = rows.Close()
	}
	return out, nil
}
