package datacompare

import (
	"context"
	"fmt"

	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
)

// ChunkRows is the number of source rows in one key range.
const ChunkRows = 10000

const reclassifyBatch = 100

// Progress receives the rows read so far on each side after every range.
type Progress func(sourceRows, targetRows uint64) error

// Run diffs one pair into store and returns its exact counts. The source reads a chunk of
// ChunkRows keys; the target then reads exactly the keys up to that chunk's last key.
func Run(ctx context.Context, store *datadiff.Store, index uint32, pair Pair, progress Progress) (datadiff.Counts, error) {
	end, err := pair.Open(ctx)
	if err != nil {
		return datadiff.Counts{}, err
	}
	defer end()
	var after []string
	var sourceRows, targetRows uint64
	for ordinal := uint32(0); ; ordinal++ {
		span := datadiff.Range{Pair: index, Ordinal: ordinal}
		var count uint64
		var last []byte
		err := pair.Scan(ctx, datadiff.Source, after, nil, ChunkRows, func(entries []datadiff.Entry) error {
			count += uint64(len(entries))
			last = entries[len(entries)-1].Key
			return store.Insert(ctx, span, datadiff.Source, entries)
		})
		if err != nil {
			return datadiff.Counts{}, err
		}
		var upTo []string
		if count == ChunkRows {
			if upTo, err = datadiff.KeyText(last); err != nil {
				return datadiff.Counts{}, err
			}
		}
		err = pair.Scan(ctx, datadiff.Target, after, upTo, 0, func(entries []datadiff.Entry) error {
			targetRows += uint64(len(entries))
			return store.Insert(ctx, span, datadiff.Target, entries)
		})
		if err != nil {
			return datadiff.Counts{}, err
		}
		sourceRows += count
		counts, err := store.FinalizeRange(ctx, span)
		if err != nil {
			return datadiff.Counts{}, err
		}
		if pair.Coverage().Tolerant && counts.Changed > 0 {
			if err := reclassify(ctx, store, span, pair); err != nil {
				return datadiff.Counts{}, err
			}
		}
		if err := progress(sourceRows, targetRows); err != nil {
			return datadiff.Counts{}, err
		}
		if upTo == nil {
			return store.PairCounts(ctx, index)
		}
		after = upTo
	}
}

// reclassify moves changed rows whose columns all match within tolerance to Same.
func reclassify(ctx context.Context, store *datadiff.Store, span datadiff.Range, pair Pair) error {
	var after *datadiff.DiffRow
	var matches [][]byte
	for {
		page, err := store.ListDiff(ctx, datadiff.ListQuery{
			Pair: span.Pair, Kind: datadiff.KindChanged, OnlySpan: &span.Ordinal, After: after, Limit: reclassifyBatch,
		})
		if err != nil {
			return err
		}
		if len(page) == 0 {
			break
		}
		after = &page[len(page)-1]
		keys := make([][]string, len(page))
		for i, row := range page {
			if keys[i], err = datadiff.KeyText(row.Key); err != nil {
				return err
			}
		}
		sources, err := pair.Rows(ctx, datadiff.Source, keys)
		if err != nil {
			return err
		}
		targets, err := pair.Rows(ctx, datadiff.Target, keys)
		if err != nil {
			return err
		}
		for i, key := range keys {
			id := KeyID(key)
			source, okSource := sources[id]
			target, okTarget := targets[id]
			if differing, _ := pair.Differing(source, target); okSource && okTarget && len(differing) == 0 {
				matches = append(matches, page[i].Key)
			}
		}
	}
	for len(matches) > 0 {
		batch := matches[:min(len(matches), engine.MaxBatchRows)]
		if _, err := store.ReclassifyChanged(ctx, span, batch); err != nil {
			return fmt.Errorf("data diff: apply tolerance: %w", err)
		}
		matches = matches[len(batch):]
	}
	return nil
}
