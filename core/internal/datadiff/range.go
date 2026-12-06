package datadiff

import (
	"context"
	"database/sql"
	"errors"
	"fmt"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// Range labels matching source and target keyset bounds within a pair.
type Range struct {
	Pair    uint32
	Ordinal uint32
}

// Entry contains the only row data written to the index.
type Entry struct {
	Key  []byte
	Hash RowHash
}

// Counts partitions the union of keys into four disjoint groups.
type Counts struct {
	OnlySource uint64
	OnlyTarget uint64
	Changed    uint64
	Same       uint64
}

// ErrRangeFinalized rejects writes after a range has been classified.
var ErrRangeFinalized = errors.New("data diff: range is already finalized")

// Insert takes a bounded batch from a matching keyset range on either side.
func (store *Store) Insert(ctx context.Context, span Range, side Side, entries []Entry) error {
	var insert string
	switch side {
	case Source:
		insert = "INSERT INTO source_rows (pair, span, key, hash) VALUES (?, ?, ?, ?)"
	case Target:
		insert = "INSERT INTO target_rows (pair, span, key, hash) VALUES (?, ?, ?, ?)"
	default:
		return ErrInvalid
	}
	if len(entries) > engine.MaxBatchRows {
		return fmt.Errorf("%w: spill batch exceeds %d rows", ErrInvalid, engine.MaxBatchRows)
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
	var finalized bool
	err = tx.QueryRowContext(ctx, "SELECT EXISTS(SELECT 1 FROM range_counts WHERE pair=? AND span=?)",
		span.Pair, span.Ordinal).Scan(&finalized)
	if err != nil {
		return spillError(ctx, err)
	}
	if finalized {
		return ErrRangeFinalized
	}
	stmt, err := tx.PrepareContext(ctx, insert)
	if err != nil {
		return spillError(ctx, err)
	}
	defer func() { _ = stmt.Close() }()
	for _, entry := range entries {
		if len(entry.Key) == 0 {
			return ErrKeyMissing
		}
		if _, err := stmt.ExecContext(ctx, span.Pair, span.Ordinal, entry.Key, entry.Hash[:]); err != nil {
			return spillError(ctx, err)
		}
	}
	if err := tx.Commit(); err != nil {
		return spillError(ctx, err)
	}
	return nil
}

const classifyRange = `
INSERT INTO diff_rows
SELECT s.pair, s.span, s.key, CASE WHEN t.key IS NULL THEN 1 ELSE 3 END
FROM source_rows s LEFT JOIN target_rows t USING (pair, span, key)
WHERE s.pair=?1 AND s.span=?2 AND (t.key IS NULL OR s.hash <> t.hash)
UNION ALL
SELECT t.pair, t.span, t.key, 2
FROM target_rows t LEFT JOIN source_rows s USING (pair, span, key)
WHERE t.pair=?1 AND t.span=?2 AND s.key IS NULL;`

const saveCounts = `
INSERT INTO range_counts
SELECT ?1, ?2, s, t, c,
	(SELECT COUNT(*) FROM source_rows WHERE pair=?1 AND span=?2)-s-c
FROM (
	SELECT COUNT(*) FILTER (WHERE kind=1) AS s,
	       COUNT(*) FILTER (WHERE kind=2) AS t,
	       COUNT(*) FILTER (WHERE kind=3) AS c
	FROM diff_rows WHERE pair=?1 AND span=?2
);`

const selectCounts = `
SELECT only_source, only_target, changed, same FROM range_counts WHERE pair=? AND span=?`

// FinalizeRange atomically classifies a complete range and returns its persisted counts on retry.
func (store *Store) FinalizeRange(ctx context.Context, span Range) (Counts, error) {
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
	if !errors.Is(err, sql.ErrNoRows) {
		return counts, err
	}
	if _, err := tx.ExecContext(ctx, classifyRange, span.Pair, span.Ordinal); err != nil {
		return Counts{}, spillError(ctx, err)
	}
	if _, err := tx.ExecContext(ctx, saveCounts, span.Pair, span.Ordinal); err != nil {
		return Counts{}, spillError(ctx, err)
	}
	counts, err = readCounts(ctx, tx, span)
	if err != nil {
		return Counts{}, err
	}
	if err := tx.Commit(); err != nil {
		return Counts{}, spillError(ctx, err)
	}
	return counts, nil
}

type countsReader interface {
	QueryRowContext(context.Context, string, ...any) *sql.Row
}

func readCounts(ctx context.Context, db countsReader, span Range) (Counts, error) {
	var counts Counts
	err := db.QueryRowContext(ctx, selectCounts, span.Pair, span.Ordinal).
		Scan(&counts.OnlySource, &counts.OnlyTarget, &counts.Changed, &counts.Same)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		err = spillError(ctx, err)
	}
	return counts, err
}

// RangeCounts returns sql.ErrNoRows until the range has been finalized.
func (store *Store) RangeCounts(ctx context.Context, span Range) (Counts, error) {
	ctx, done, err := store.beginOperation(ctx)
	if err != nil {
		return Counts{}, err
	}
	defer done()
	return readCounts(ctx, store.db, span)
}

// PairCounts totals the ranges finalized so far for a pair.
func (store *Store) PairCounts(ctx context.Context, pair uint32) (Counts, error) {
	ctx, done, err := store.beginOperation(ctx)
	if err != nil {
		return Counts{}, err
	}
	defer done()
	var counts Counts
	err = store.db.QueryRowContext(ctx, `
SELECT COALESCE(SUM(only_source), 0), COALESCE(SUM(only_target), 0),
       COALESCE(SUM(changed), 0), COALESCE(SUM(same), 0)
FROM range_counts WHERE pair=?`, pair).
		Scan(&counts.OnlySource, &counts.OnlyTarget, &counts.Changed, &counts.Same)
	if err != nil {
		return Counts{}, spillError(ctx, err)
	}
	return counts, nil
}
