package datasync

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
)

func applyMongoTable(
	ctx context.Context,
	store *datadiff.Store,
	tp *TablePlan,
	dir Direction,
	deletesOnly bool,
	skipInserts bool,
	batchSize int,
	res *ApplyResult,
	onProgress ProgressFunc,
) error {
	mp := tp.Pair.(datacompare.MongoSyncAccess)
	toEp := mp.SideEndpoint(dir.ToSide())
	writer, ok := engine.As[engine.DocumentBulkWriter](toEp.Conn)
	if !ok {
		return newError(ErrUnsupported, "target Mongo connection does not support bulk writes", "")
	}

	return streamTableItems(ctx, store, tp, dir, true, batchSize, func(items []PlanItem) error {
		var filtered []PlanItem
		for _, it := range items {
			if deletesOnly && it.Op != OpDelete {
				continue
			}
			if !deletesOnly && it.Op == OpDelete {
				continue
			}
			if skipInserts && it.Op == OpInsert {
				continue
			}
			filtered = append(filtered, it)
		}
		if len(filtered) == 0 {
			return nil
		}

		keys := make([][]string, len(filtered))
		for i, it := range filtered {
			keys[i] = it.KeyTexts
		}
		fromDocs, err := mp.Documents(ctx, dir.FromSide(), keys)
		if err != nil {
			return redactEngineErr("read source documents", err)
		}
		toDocs, err := mp.Documents(ctx, dir.ToSide(), keys)
		if err != nil {
			return redactEngineErr("read target documents", err)
		}

		var bulkOps []engine.BulkWriteOp
		var appliedKeys [][]byte
		var insCount, updCount, delCount uint64

		for _, it := range filtered {
			keyID := datacompare.KeyID(it.KeyTexts)
			fromDoc, hasFromDoc := fromDocs[keyID]
			toDoc, hasToDoc := toDocs[keyID]
			expFrom, expTo, hasExpFrom, hasExpTo := expectedHashes(it, dir)

			switch it.Op {
			case OpInsert:
				if !hasFromDoc || hasToDoc {
					res.recordConflict(it.KeyTexts)
					continue
				}
				hashed, err := mp.HashDoc(dir.FromSide(), fromDoc)
				if err != nil || !hasExpFrom || hashed.Hash != expFrom {
					res.recordConflict(it.KeyTexts)
					continue
				}
				merged, err := buildMongoReplacement(fromDoc, "", mp.Ignored(dir.FromSide()), mp.Ignored(dir.ToSide()))
				if err != nil {
					return newError(ErrInvalid, "cannot format document for insert", "")
				}
				bulkOps = append(bulkOps, engine.BulkWriteOp{Kind: engine.BulkInsert, Document: merged})
				appliedKeys = append(appliedKeys, it.KeyBytes)
				insCount++

			case OpUpdate:
				if !hasFromDoc || !hasToDoc {
					res.recordConflict(it.KeyTexts)
					continue
				}
				hFrom, errFrom := mp.HashDoc(dir.FromSide(), fromDoc)
				hTo, errTo := mp.HashDoc(dir.ToSide(), toDoc)
				if errFrom != nil || errTo != nil || !hasExpFrom || !hasExpTo || hFrom.Hash != expFrom || hTo.Hash != expTo {
					res.recordConflict(it.KeyTexts)
					continue
				}
				merged, err := buildMongoReplacement(fromDoc, toDoc, mp.Ignored(dir.FromSide()), mp.Ignored(dir.ToSide()))
				if err != nil {
					return newError(ErrInvalid, "cannot format replacement document", "")
				}
				bulkOps = append(bulkOps, engine.BulkWriteOp{Kind: engine.BulkReplace, ID: it.KeyTexts[0], Document: merged, Expected: toDoc})
				appliedKeys = append(appliedKeys, it.KeyBytes)
				updCount++

			case OpDelete:
				if hasFromDoc || !hasToDoc {
					res.recordConflict(it.KeyTexts)
					continue
				}
				hTo, errTo := mp.HashDoc(dir.ToSide(), toDoc)
				if errTo != nil || !hasExpTo || hTo.Hash != expTo {
					res.recordConflict(it.KeyTexts)
					continue
				}
				bulkOps = append(bulkOps, engine.BulkWriteOp{Kind: engine.BulkDelete, ID: it.KeyTexts[0], Expected: toDoc})
				appliedKeys = append(appliedKeys, it.KeyBytes)
				delCount++
			}
		}

		if len(bulkOps) == 0 {
			return nil
		}

		runCtx, finish, err := toEp.Begin(ctx)
		if err != nil {
			return err
		}
		committed, writeErr := writer.BulkWrite(runCtx, toEp.Table.GetDatabase(), toEp.Table.GetTable(), bulkOps)
		finish()
		if writeErr != nil {
			if n := min(int(committed), len(bulkOps)); committed > 0 && n > 0 { //nolint:gosec // bounded by len(bulkOps)
				var pIns, pUpd, pDel uint64
				for _, op := range bulkOps[:n] {
					switch op.Kind {
					case engine.BulkInsert:
						pIns++
					case engine.BulkReplace:
						pUpd++
					case engine.BulkDelete:
						pDel++
					}
				}
				if err := store.MarkApplied(ctx, tp.PairIndex, int(dir), appliedKeys[:n]); err != nil {
					return err
				}
				res.Inserted += pIns
				res.Updated += pUpd
				res.Deleted += pDel
				if onProgress != nil {
					_ = onProgress(res.committed(), res.Total)
				}
			}
			return redactEngineErr("apply mongo bulk write", writeErr)
		}

		if err := store.MarkApplied(ctx, tp.PairIndex, int(dir), appliedKeys); err != nil {
			return err
		}
		res.Inserted += insCount
		res.Updated += updCount
		res.Deleted += delCount
		if onProgress != nil {
			if err := onProgress(res.committed(), res.Total); err != nil {
				return err
			}
		}
		return nil
	})
}
