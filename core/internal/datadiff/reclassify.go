package datadiff

import (
	"context"
	"database/sql"
	"errors"
	"fmt"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// ReclassifyChanged moves tolerance matches to Same atomically and is safe to retry.
func (store *Store) ReclassifyChanged(ctx context.Context, span Range, keys [][]byte) (Counts, error) {
	if len(keys) > engine.MaxBatchRows {
		return Counts{}, fmt.Errorf("%w: tolerance batch exceeds %d keys", ErrInvalid, engine.MaxBatchRows)
	}
	ctx, done, err := store.beginOperation(ctx)
	if err != nil {
		return Counts{}, err
	}
	defer done()
	tx, err := store.db.BeginTx(ctx, nil)
	if err != nil {
		return Counts{}, spillError(ctx, err)
	}
	defer func() { _ = tx.Rollback() }()
	counts, err := readCounts(ctx, tx, span)
	if errors.Is(err, sql.ErrNoRows) {
		return Counts{}, fmt.Errorf("%w: finalize the range before applying tolerance", ErrInvalid)
	}
	if err != nil {
		return Counts{}, err
	}
	matches, err := deleteToleranceMatches(ctx, tx, span, keys)
	if err != nil {
		return Counts{}, err
	}
	if matches > 0 {
		_, err = tx.ExecContext(ctx, `UPDATE range_counts SET changed=changed-?1, same=same+?1
WHERE pair=?2 AND span=?3`, matches, span.Pair, span.Ordinal)
		if err != nil {
			return Counts{}, spillError(ctx, err)
		}
	}
	if err := tx.Commit(); err != nil {
		return Counts{}, spillError(ctx, err)
	}
	counts.Changed -= matches
	counts.Same += matches
	return counts, nil
}

func deleteToleranceMatches(ctx context.Context, tx *sql.Tx, span Range, keys [][]byte) (uint64, error) {
	stmt, err := tx.PrepareContext(ctx, "DELETE FROM diff_rows WHERE pair=? AND span=? AND key=? AND kind=3")
	if err != nil {
		return 0, spillError(ctx, err)
	}
	defer func() { _ = stmt.Close() }()
	var matches uint64
	for _, key := range keys {
		if len(key) == 0 {
			return 0, ErrKeyMissing
		}
		result, err := stmt.ExecContext(ctx, span.Pair, span.Ordinal, key)
		if err != nil {
			return 0, spillError(ctx, err)
		}
		deleted, err := result.RowsAffected()
		if err != nil || deleted < 0 {
			return 0, spillError(ctx, err)
		}
		matches += uint64(deleted)
	}
	return matches, nil
}
