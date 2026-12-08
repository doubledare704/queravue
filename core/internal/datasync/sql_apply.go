package datasync

import (
	"context"
	"time"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlutil"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

type discardSink struct{}

func (discardSink) Columns([]engine.Column) error { return nil }
func (discardSink) Batch([][]engine.Value) error  { return nil }

// beforeTargetTx is an unexported hook used in tests to simulate concurrent target mutations.
var beforeTargetTx func()

type preparedSQLOp struct {
	keyBytes []byte
	op       OpKind
	stmt     sqldialect.DMLStatement
}

type batchOutcome struct {
	appliedKeys  [][]byte
	noopKeys     [][]byte
	conflictKeys [][]string
	inserted     uint64
	updated      uint64
	deleted      uint64
}

func applySQLTable(
	ctx context.Context,
	store *datadiff.Store,
	tp *TablePlan,
	dir Direction,
	deletesOnly bool,
	skipInserts bool,
	deferConstraints bool,
	batchSize int,
	res *ApplyResult,
	onProgress ProgressFunc,
) (bool, error) {
	sqlPair := tp.Pair.(datacompare.SQLSyncAccess)
	toEp := sqlPair.SideEndpoint(dir.ToSide())
	ex, ok := engine.As[engine.Executor](toEp.Conn)
	if !ok {
		return false, newError(ErrUnsupported, "target engine cannot execute SQL", "")
	}

	hadInsert := false
	err := streamTableItems(ctx, store, tp, dir, true, batchSize, func(items []PlanItem) error {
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
		fromRows, err := sqlPair.Rows(ctx, dir.FromSide(), keys)
		if err != nil {
			return redactEngineErr("read source rows", err)
		}

		if beforeTargetTx != nil {
			beforeTargetTx()
		}

		outcome, err := execSQLBatchInTx(ctx, toEp, ex, sqlPair, tp, dir, filtered, keys, fromRows, deferConstraints)
		if err != nil {
			return err
		}

		markKeys := make([][]byte, 0, len(outcome.appliedKeys)+len(outcome.noopKeys))
		markKeys = append(markKeys, outcome.appliedKeys...)
		markKeys = append(markKeys, outcome.noopKeys...)
		if err := store.MarkApplied(ctx, tp.PairIndex, int(dir), markKeys); err != nil {
			return err
		}
		for _, ck := range outcome.conflictKeys {
			res.recordConflict(ck)
		}
		if outcome.inserted > 0 {
			hadInsert = true
		}
		res.Inserted += outcome.inserted
		res.Updated += outcome.updated
		res.Deleted += outcome.deleted
		if onProgress != nil && (len(markKeys) > 0 || len(outcome.conflictKeys) > 0) {
			if err := onProgress(res.committed(), res.Total); err != nil {
				return err
			}
		}
		return nil
	})
	return hadInsert, err
}

func execSQLBatchInTx(
	ctx context.Context,
	toEp datacompare.Endpoint,
	ex engine.Executor,
	sqlPair datacompare.SQLSyncAccess,
	tp *TablePlan,
	dir Direction,
	items []PlanItem,
	keys [][]string,
	fromRows map[string]datacompare.Row,
	deferConstraints bool,
) (batchOutcome, error) {
	runCtx, finish, err := toEp.Begin(ctx)
	if err != nil {
		return batchOutcome{}, err
	}
	defer finish()

	var out batchOutcome
	d := toEp.Dialect
	txErr := sqlutil.RunTransaction(runCtx, ex, d.Begin(), func(txCtx context.Context) error {
		if deferConstraints {
			if deferSQL := sqldialect.BuildDeferConstraints(d); deferSQL != "" {
				if _, err := ex.Execute(txCtx, engine.Statement{SQL: deferSQL}, discardSink{}); err != nil {
					return err
				}
			}
		}
		toRows, err := sqlPair.ReadRowsInTx(txCtx, ex, dir.ToSide(), keys)
		if err != nil {
			return err
		}

		ops, batchOut, err := buildSQLOps(sqlPair, tp, dir, items, fromRows, toRows)
		if err != nil {
			return err
		}
		out = batchOut
		if len(ops) == 0 {
			return nil
		}

		if out.inserted > 0 {
			if toggleOn := sqldialect.BuildIdentityInsertToggle(d, tp.Meta.DML, true); toggleOn != "" {
				if _, err := ex.Execute(txCtx, engine.Statement{SQL: toggleOn}, discardSink{}); err != nil {
					return err
				}
				defer func() {
					toggleOff := sqldialect.BuildIdentityInsertToggle(d, tp.Meta.DML, false)
					offCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), 5*time.Second)
					defer cancel()
					_, _ = ex.Execute(offCtx, engine.Statement{SQL: toggleOff}, discardSink{})
				}()
			}
		}
		for _, op := range ops {
			if _, err := ex.Execute(txCtx, engine.Statement{SQL: op.stmt.SQL, Params: op.stmt.Params}, discardSink{}); err != nil {
				return err
			}
		}
		return nil
	})
	if txErr != nil {
		return batchOutcome{}, redactEngineErr("apply batch", txErr)
	}
	return out, nil
}

func buildSQLOps(
	sqlPair datacompare.SQLSyncAccess,
	tp *TablePlan,
	dir Direction,
	items []PlanItem,
	fromRows map[string]datacompare.Row,
	toRows map[string]datacompare.Row,
) ([]preparedSQLOp, batchOutcome, error) {
	d := sqlPair.SideEndpoint(dir.ToSide()).Dialect
	var ops []preparedSQLOp
	var out batchOutcome

	for _, it := range items {
		keyID := datacompare.KeyID(it.KeyTexts)
		fromRow, hasFromRow := fromRows[keyID]
		toRow, hasToRow := toRows[keyID]
		expFrom, expTo, hasExpFrom, hasExpTo := expectedHashes(it, dir)

		switch it.Op {
		case OpInsert:
			if !hasFromRow || hasToRow {
				out.conflictKeys = append(out.conflictKeys, it.KeyTexts)
				continue
			}
			h, err := sqlPair.HashRow(dir.FromSide(), fromRow)
			if err != nil || !hasExpFrom || h != expFrom {
				out.conflictKeys = append(out.conflictKeys, it.KeyTexts)
				continue
			}
			cols, vals := writableColumnsFromFromSide(sqlPair, tp, dir, fromRow)
			stmt, err := sqldialect.BuildInsert(d, tp.Meta.DML, cols, vals, false)
			if err != nil {
				return nil, batchOutcome{}, err
			}
			ops = append(ops, preparedSQLOp{keyBytes: it.KeyBytes, op: OpInsert, stmt: stmt})
			out.appliedKeys = append(out.appliedKeys, it.KeyBytes)
			out.inserted++

		case OpUpdate:
			if !hasFromRow || !hasToRow {
				out.conflictKeys = append(out.conflictKeys, it.KeyTexts)
				continue
			}
			hFrom, errFrom := sqlPair.HashRow(dir.FromSide(), fromRow)
			hTo, errTo := sqlPair.HashRow(dir.ToSide(), toRow)
			if errFrom != nil || errTo != nil || !hasExpFrom || !hasExpTo || hFrom != expFrom || hTo != expTo {
				out.conflictKeys = append(out.conflictKeys, it.KeyTexts)
				continue
			}
			setCols, setVals := changedWritableColumns(sqlPair, tp, dir, fromRow, toRow)
			if len(setCols) == 0 {
				out.noopKeys = append(out.noopKeys, it.KeyBytes)
				continue
			}
			keyVals, err := sqlPair.KeyValues(dir.ToSide(), it.KeyTexts)
			if err != nil {
				return nil, batchOutcome{}, err
			}
			stmt, err := sqldialect.BuildUpdate(d, tp.Meta.DML, setCols, setVals, tp.KeyCols, keyVals, false)
			if err != nil {
				return nil, batchOutcome{}, err
			}
			ops = append(ops, preparedSQLOp{keyBytes: it.KeyBytes, op: OpUpdate, stmt: stmt})
			out.appliedKeys = append(out.appliedKeys, it.KeyBytes)
			out.updated++

		case OpDelete:
			if hasFromRow || !hasToRow {
				out.conflictKeys = append(out.conflictKeys, it.KeyTexts)
				continue
			}
			hTo, errTo := sqlPair.HashRow(dir.ToSide(), toRow)
			if errTo != nil || !hasExpTo || hTo != expTo {
				out.conflictKeys = append(out.conflictKeys, it.KeyTexts)
				continue
			}
			keyVals, err := sqlPair.KeyValues(dir.ToSide(), it.KeyTexts)
			if err != nil {
				return nil, batchOutcome{}, err
			}
			stmt, err := sqldialect.BuildDelete(d, tp.Meta.DML, tp.KeyCols, keyVals, false)
			if err != nil {
				return nil, batchOutcome{}, err
			}
			ops = append(ops, preparedSQLOp{keyBytes: it.KeyBytes, op: OpDelete, stmt: stmt})
			out.appliedKeys = append(out.appliedKeys, it.KeyBytes)
			out.deleted++
		}
	}
	return ops, out, nil
}

// applyDeferredCycleInserts streams batches for multi-table FK cycles into one deferred transaction
// without buffering prepared statements or row values across batches.
func applyDeferredCycleInserts(
	ctx context.Context,
	store *datadiff.Store,
	plan *Plan,
	batchSize int,
	res *ApplyResult,
	insertedTables map[int]bool,
	onProgress ProgressFunc,
) error {
	var firstEp datacompare.Endpoint
	var hasEp bool
	for _, idx := range plan.InsertOrder {
		if !plan.CycleTables[idx] {
			continue
		}
		tp := plan.Tables[idx]
		if !tp.IsMongo && tp.InsertCount > 0 {
			firstEp = tp.Pair.(datacompare.SQLSyncAccess).SideEndpoint(plan.Direction.ToSide())
			hasEp = true
			break
		}
	}
	if !hasEp {
		return nil
	}
	ex, ok := engine.As[engine.Executor](firstEp.Conn)
	if !ok {
		return newError(ErrUnsupported, "target engine cannot execute SQL", "")
	}
	runCtx, finish, err := firstEp.Begin(ctx)
	if err != nil {
		return err
	}
	defer finish()

	type committedTable struct {
		idx       int
		pairIndex uint32
		keys      [][]byte
		conflicts [][]string
		inserted  uint64
	}
	var committed []committedTable

	d := firstEp.Dialect
	txErr := sqlutil.RunTransaction(runCtx, ex, d.Begin(), func(txCtx context.Context) error {
		if deferSQL := sqldialect.BuildDeferConstraints(d); deferSQL != "" {
			if _, err := ex.Execute(txCtx, engine.Statement{SQL: deferSQL}, discardSink{}); err != nil {
				return err
			}
		}
		for _, idx := range plan.InsertOrder {
			if !plan.CycleTables[idx] {
				continue
			}
			tp := plan.Tables[idx]
			if tp.IsMongo || tp.InsertCount == 0 {
				continue
			}
			sqlPair := tp.Pair.(datacompare.SQLSyncAccess)
			ct := committedTable{idx: idx, pairIndex: tp.PairIndex}
			err := streamTableItems(ctx, store, tp, plan.Direction, true, batchSize, func(items []PlanItem) error {
				var inserts []PlanItem
				for _, it := range items {
					if it.Op == OpInsert {
						inserts = append(inserts, it)
					}
				}
				if len(inserts) == 0 {
					return nil
				}
				keys := make([][]string, len(inserts))
				for i, it := range inserts {
					keys[i] = it.KeyTexts
				}
				fromRows, err := sqlPair.Rows(ctx, plan.Direction.FromSide(), keys)
				if err != nil {
					return err
				}
				toRows, err := sqlPair.ReadRowsInTx(txCtx, ex, plan.Direction.ToSide(), keys)
				if err != nil {
					return err
				}
				ops, out, err := buildSQLOps(sqlPair, tp, plan.Direction, inserts, fromRows, toRows)
				if err != nil {
					return err
				}
				for _, op := range ops {
					if _, err := ex.Execute(txCtx, engine.Statement{SQL: op.stmt.SQL, Params: op.stmt.Params}, discardSink{}); err != nil {
						return err
					}
				}
				ct.keys = append(ct.keys, out.appliedKeys...)
				ct.conflicts = append(ct.conflicts, out.conflictKeys...)
				ct.inserted += out.inserted
				return nil
			})
			if err != nil {
				return err
			}
			committed = append(committed, ct)
		}
		return nil
	})
	if txErr != nil {
		return redactEngineErr("apply deferred cycle batch", txErr)
	}

	for _, ct := range committed {
		if len(ct.keys) > 0 {
			if err := store.MarkApplied(ctx, ct.pairIndex, int(plan.Direction), ct.keys); err != nil {
				return err
			}
		}
		for _, ck := range ct.conflicts {
			res.recordConflict(ck)
		}
		res.Inserted += ct.inserted
		if ct.inserted > 0 {
			insertedTables[ct.idx] = true
		}
	}
	if onProgress != nil {
		return onProgress(res.committed(), res.Total)
	}
	return nil
}

func resetTargetSequence(ctx context.Context, tp *TablePlan, dir Direction) error {
	sqlPair := tp.Pair.(datacompare.SQLSyncAccess)
	toEp := sqlPair.SideEndpoint(dir.ToSide())
	resetSQL := sqldialect.BuildSequenceReset(toEp.Dialect, tp.Meta.DML, tp.Meta.DML.IdentityCol)
	if resetSQL == "" {
		return nil
	}
	ex, ok := engine.As[engine.Executor](toEp.Conn)
	if !ok {
		return nil
	}
	runCtx, finish, err := toEp.Begin(ctx)
	if err != nil {
		return err
	}
	defer finish()
	if _, err := ex.Execute(runCtx, engine.Statement{SQL: resetSQL}, discardSink{}); err != nil {
		return redactEngineErr("reset sequence", err)
	}
	return nil
}
