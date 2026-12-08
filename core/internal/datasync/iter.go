package datasync

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/datadiff"
)

func streamTableItems(ctx context.Context, store *datadiff.Store, tp *TablePlan, dir Direction, skipApplied bool, batchSize int, handle func([]PlanItem) error) error {
	if len(tp.Selection.GetKeys()) > 0 {
		for start := 0; start < len(tp.ExplicitItems); start += batchSize {
			end := min(start+batchSize, len(tp.ExplicitItems))
			if err := handle(tp.ExplicitItems[start:end]); err != nil {
				return err
			}
		}
		return nil
	}
	allowed := allowedDiffKinds(tp.Selection)
	if len(allowed) == 0 {
		return nil
	}
	var after *datadiff.DiffRow
	var buf []PlanItem
	flush := func() error {
		if len(buf) == 0 {
			return nil
		}
		err := handle(buf)
		buf = buf[:0]
		return err
	}
	for {
		entries, err := store.ListDiffWithHashes(ctx, datadiff.ListQuery{Pair: tp.PairIndex, After: after, Limit: batchSize})
		if err != nil {
			return err
		}
		if len(entries) == 0 {
			return flush()
		}
		last := entries[len(entries)-1]
		after = &datadiff.DiffRow{Span: last.Span, Key: last.Key, Kind: last.Kind}

		var keys [][]byte
		if skipApplied {
			for _, e := range entries {
				if allowed[e.Kind] {
					keys = append(keys, e.Key)
				}
			}
		}
		var applied map[string]bool
		if skipApplied && len(keys) > 0 {
			applied, err = store.AppliedSet(ctx, tp.PairIndex, int(dir), keys)
			if err != nil {
				return err
			}
		}
		for _, e := range entries {
			if !allowed[e.Kind] || applied[string(e.Key)] {
				continue
			}
			op, ok := opForDiffKind(e.Kind, dir)
			if !ok {
				continue
			}
			texts, err := datadiff.KeyText(e.Key)
			if err != nil {
				return err
			}
			buf = append(buf, PlanItem{
				KeyBytes:   e.Key,
				KeyTexts:   texts,
				Op:         op,
				SourceHash: e.SourceHash,
				TargetHash: e.TargetHash,
				HasSource:  e.HasSource,
				HasTarget:  e.HasTarget,
			})
			if len(buf) >= batchSize {
				if err := flush(); err != nil {
					return err
				}
			}
		}
	}
}
