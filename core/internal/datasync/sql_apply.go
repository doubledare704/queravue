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

type preparedSQLOp struct {
	keyBytes []byte
	op       OpKind
	stmt     sqldialect.DMLStatement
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

		ops, insCount, updCount, delCount, err := prepareSQLBatch(ctx, sqlPair, tp, dir, filtered, res)
		if err != nil {
			return err
		}
		if len(ops) == 0 {
			return nil
		}

		if err := execSQLBatch(ctx, toEp, ex, tp.Meta.DML, ops, insCount > 0, deferConstraints); err != nil {
			return err
		}

		keys := make([][]byte, len(ops))
		for i, op := range ops {
			keys[i] = op.keyBytes
		}
		if err := store.MarkApplied(ctx, tp.PairIndex, int(dir), keys); err != nil {
			return err
		}
		if insCount > 0 {
			hadInsert = true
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
	return hadInsert, err
}

func prepareSQLBatch(
	ctx context.Context,
	sqlPair datacompare.SQLSyncAccess,
	tp *TablePlan,
	dir Direction,
	items []PlanItem,
	res *ApplyResult,
) (ops []preparedSQLOp, insCount, updCount, delCount uint64, err error) {
	d := sqlPair.SideEndpoint(dir.ToSide()).Dialect
	keys := make([][]string, len(items))
	for i, it := range items {
		keys[i] = it.KeyTexts
	}
	fromRows, err := sqlPair.Rows(ctx, dir.FromSide(), keys)
	if err != nil {
		return nil, 0, 0, 0, redactEngineErr("read source rows", err)
	}
	toRows, err := sqlPair.Rows(ctx, dir.ToSide(), keys)
	if err != nil {
		return nil, 0, 0, 0, redactEngineErr("read target rows", err)
	}

	for _, it := range items {
		keyID := datacompare.KeyID(it.KeyTexts)
		fromRow, hasFromRow := fromRows[keyID]
		toRow, hasToRow := toRows[keyID]
		expFrom, expTo, hasExpFrom, hasExpTo := expectedHashes(it, dir)

		switch it.Op {
		case OpInsert:
			if !hasFromRow || hasToRow {
				res.recordConflict(it.KeyTexts)
				continue
			}
			h, err := sqlPair.HashRow(dir.FromSide(), fromRow)
			if err != nil || !hasExpFrom || h != expFrom {
				res.recordConflict(it.KeyTexts)
				continue
			}
			cols, vals := writableColumnsFromFromSide(sqlPair, tp, dir, fromRow)
			stmt, err := sqldialect.BuildInsert(d, tp.Meta.DML, cols, vals, false)
			if err != nil {
				return nil, 0, 0, 0, redactEngineErr("build insert", err)
			}
			ops = append(ops, preparedSQLOp{keyBytes: it.KeyBytes, op: OpInsert, stmt: stmt})
			insCount++

		case OpUpdate:
			if !hasFromRow || !hasToRow {
				res.recordConflict(it.KeyTexts)
				continue
			}
			hFrom, errFrom := sqlPair.HashRow(dir.FromSide(), fromRow)
			hTo, errTo := sqlPair.HashRow(dir.ToSide(), toRow)
			if errFrom != nil || errTo != nil || !hasExpFrom || !hasExpTo || hFrom != expFrom || hTo != expTo {
				res.recordConflict(it.KeyTexts)
				continue
			}
			setCols, setVals := changedWritableColumns(sqlPair, tp, dir, fromRow, toRow)
			if len(setCols) == 0 {
				continue
			}
			keyVals, err := sqlPair.KeyValues(dir.ToSide(), it.KeyTexts)
			if err != nil {
				return nil, 0, 0, 0, err
			}
			stmt, err := sqldialect.BuildUpdate(d, tp.Meta.DML, setCols, setVals, tp.KeyCols, keyVals, false)
			if err != nil {
				return nil, 0, 0, 0, redactEngineErr("build update", err)
			}
			ops = append(ops, preparedSQLOp{keyBytes: it.KeyBytes, op: OpUpdate, stmt: stmt})
			updCount++

		case OpDelete:
			if hasFromRow || !hasToRow {
				res.recordConflict(it.KeyTexts)
				continue
			}
			hTo, errTo := sqlPair.HashRow(dir.ToSide(), toRow)
			if errTo != nil || !hasExpTo || hTo != expTo {
				res.recordConflict(it.KeyTexts)
				continue
			}
			keyVals, err := sqlPair.KeyValues(dir.ToSide(), it.KeyTexts)
			if err != nil {
				return nil, 0, 0, 0, err
			}
			stmt, err := sqldialect.BuildDelete(d, tp.Meta.DML, tp.KeyCols, keyVals, false)
			if err != nil {
				return nil, 0, 0, 0, redactEngineErr("build delete", err)
			}
			ops = append(ops, preparedSQLOp{keyBytes: it.KeyBytes, op: OpDelete, stmt: stmt})
			delCount++
		}
	}
	return ops, insCount, updCount, delCount, nil
}

func execSQLBatch(
	ctx context.Context,
	toEp datacompare.Endpoint,
	ex engine.Executor,
	dmlTbl sqldialect.DMLTable,
	ops []preparedSQLOp,
	hasInserts bool,
	deferConstraints bool,
) error {
	runCtx, finish, err := toEp.Begin(ctx)
	if err != nil {
		return err
	}
	defer finish()

	d := toEp.Dialect
	txErr := sqlutil.RunTransaction(runCtx, ex, d.Begin(), func(txCtx context.Context) error {
		if deferConstraints {
			if deferSQL := sqldialect.BuildDeferConstraints(d); deferSQL != "" {
				if _, err := ex.Execute(txCtx, engine.Statement{SQL: deferSQL}, discardSink{}); err != nil {
					return err
				}
			}
		}
		if hasInserts {
			if toggleOn := sqldialect.BuildIdentityInsertToggle(d, dmlTbl, true); toggleOn != "" {
				if _, err := ex.Execute(txCtx, engine.Statement{SQL: toggleOn}, discardSink{}); err != nil {
					return err
				}
				defer func() {
					toggleOff := sqldialect.BuildIdentityInsertToggle(d, dmlTbl, false)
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
		return redactEngineErr("apply batch", txErr)
	}
	return nil
}

// applyDeferredCycleInserts runs inserts for multi-table FK cycles in one deferred transaction.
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
	type tableOps struct {
		tp  *TablePlan
		ops []preparedSQLOp
	}
	var all []tableOps

	for _, idx := range plan.InsertOrder {
		if !plan.CycleTables[idx] {
			continue
		}
		tp := plan.Tables[idx]
		if tp.IsMongo || tp.InsertCount == 0 {
			continue
		}
		sqlPair := tp.Pair.(datacompare.SQLSyncAccess)
		if !hasEp {
			firstEp = sqlPair.SideEndpoint(plan.Direction.ToSide())
			hasEp = true
		}
		var ops []preparedSQLOp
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
			batchOps, _, _, _, err := prepareSQLBatch(ctx, sqlPair, tp, plan.Direction, inserts, res)
			if err != nil {
				return err
			}
			ops = append(ops, batchOps...)
			return nil
		})
		if err != nil {
			return err
		}
		if len(ops) > 0 {
			all = append(all, tableOps{tp: tp, ops: ops})
		}
	}
	if len(all) == 0 || !hasEp {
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

	d := firstEp.Dialect
	txErr := sqlutil.RunTransaction(runCtx, ex, d.Begin(), func(txCtx context.Context) error {
		if deferSQL := sqldialect.BuildDeferConstraints(d); deferSQL != "" {
			if _, err := ex.Execute(txCtx, engine.Statement{SQL: deferSQL}, discardSink{}); err != nil {
				return err
			}
		}
		for _, t := range all {
			for _, op := range t.ops {
				if _, err := ex.Execute(txCtx, engine.Statement{SQL: op.stmt.SQL, Params: op.stmt.Params}, discardSink{}); err != nil {
					return err
				}
			}
		}
		return nil
	})
	if txErr != nil {
		return redactEngineErr("apply deferred cycle batch", txErr)
	}
	for _, t := range all {
		keys := make([][]byte, len(t.ops))
		for i, op := range t.ops {
			keys[i] = op.keyBytes
		}
		if err := store.MarkApplied(ctx, t.tp.PairIndex, int(plan.Direction), keys); err != nil {
			return err
		}
		res.Inserted += uint64(len(t.ops))
		for i, candidate := range plan.Tables {
			if candidate == t.tp {
				insertedTables[i] = true
				break
			}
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
