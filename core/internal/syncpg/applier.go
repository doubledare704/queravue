package syncpg

import (
	"context"
	"errors"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strings"
	"sync"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

const (
	defaultBatchSize     = 1000
	defaultFlushInterval = 250 * time.Millisecond
)

// ApplierConfig configures a PostgreSQL streaming Applier.
type ApplierConfig struct {
	BatchSize     int
	FlushInterval time.Duration
	ReplayDeletes bool
	TargetConn    *pgx.Conn
	SourceConn    *pgx.Conn
	Checkpoints   CheckpointStore
	Ack           func(context.Context, changesource.Checkpoint) error
	Tables        []*ResolvedTable
	Logger        *slog.Logger
}

// ApplierStats summarizes applier progress without row values.
type ApplierStats struct {
	Applied        uint64
	SkippedDeletes uint64
	LastCheckpoint changesource.Checkpoint
	LastLag        time.Duration
}

// Applier applies committed source transactions to a PostgreSQL target in
// commit order with idempotent key-based writes.
type Applier struct {
	cfg     ApplierConfig
	log     *slog.Logger
	bySrc   map[changesource.Table]*ResolvedTable
	upsert  map[changesource.Table]string
	delSQL  map[changesource.Table]string
	fetchBy map[changesource.Table]string

	pending           []changesource.Change
	pendingEnd        changesource.Checkpoint
	pendingCommitTime time.Time

	statsMu sync.Mutex
	stats   ApplierStats
}

// NewApplier creates an Applier for the given resolved tables.
func NewApplier(cfg ApplierConfig) (*Applier, error) {
	if cfg.TargetConn == nil {
		return nil, errors.New("syncpg: TargetConn is required")
	}
	if cfg.BatchSize <= 0 {
		cfg.BatchSize = defaultBatchSize
	}
	if cfg.FlushInterval <= 0 {
		cfg.FlushInterval = defaultFlushInterval
	}
	log := cfg.Logger
	if log == nil {
		log = slog.Default()
	}
	a := &Applier{
		cfg:     cfg,
		log:     log,
		bySrc:   make(map[changesource.Table]*ResolvedTable, len(cfg.Tables)),
		upsert:  make(map[changesource.Table]string, len(cfg.Tables)),
		delSQL:  make(map[changesource.Table]string, len(cfg.Tables)),
		fetchBy: make(map[changesource.Table]string, len(cfg.Tables)),
	}
	for _, rt := range cfg.Tables {
		src := normTable(rt.Source)
		a.bySrc[src] = rt
		a.upsert[src] = buildUpsertSQL(rt)
		a.delSQL[src] = buildDeleteSQL(rt)
		a.fetchBy[src] = buildFetchByKeySQL(rt)
	}
	return a, nil
}

// Stats returns a snapshot of the applier's counters.
func (a *Applier) Stats() ApplierStats {
	a.statsMu.Lock()
	defer a.statsMu.Unlock()
	return a.stats
}

// Run streams transactions from src starting at from and applies them until
// ctx is cancelled or an error occurs.
func (a *Applier) Run(ctx context.Context, src changesource.Source, spec changesource.Spec, from changesource.Checkpoint) error {
	streamCtx, cancelStream := context.WithCancel(ctx)
	defer cancelStream()

	txCh := make(chan changesource.Transaction, 8)
	streamErrCh := make(chan error, 1)

	var wg sync.WaitGroup
	wg.Add(1)
	go func() {
		defer wg.Done()
		defer close(txCh)
		defer func() {
			if r := recover(); r != nil {
				a.log.Error("syncpg stream panic", "panic", r, "stack", string(debug.Stack()))
				crashreport.Record("syncpg stream panic", r)
				streamErrCh <- fmt.Errorf("syncpg: stream panic: %v", r)
			}
		}()
		err := src.Stream(streamCtx, spec, from, func(tx changesource.Transaction) error {
			select {
			case txCh <- tx:
				return nil
			case <-streamCtx.Done():
				return streamCtx.Err()
			}
		})
		streamErrCh <- err
	}()

	ticker := time.NewTicker(a.cfg.FlushInterval)
	defer ticker.Stop()

	var applyErr error
	for txCh != nil {
		select {
		case tx, ok := <-txCh:
			if !ok {
				txCh = nil
				continue
			}
			if err := a.ApplyTransaction(ctx, tx); err != nil {
				applyErr = err
				cancelStream()
				txCh = nil
			}
		case <-ticker.C:
			if err := a.Flush(ctx); err != nil {
				applyErr = err
				cancelStream()
				txCh = nil
			}
		}
	}

	wg.Wait()
	streamErr := <-streamErrCh
	if applyErr != nil {
		return applyErr
	}
	flushCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), cleanupTimeout)
	defer cancel()
	if err := a.Flush(flushCtx); err != nil {
		return err
	}
	return mapStreamError(streamErr)
}

func mapStreamError(err error) error {
	if err == nil {
		return nil
	}
	if errors.Is(err, changesource.ErrSchemaDrift) {
		return &NeedsAttentionError{
			Code:    CodeSchemaDrift,
			Message: "source schema no longer matches the sync mapping",
			Hint:    "Run a schema diff to reconcile the target before resuming.",
			Cause:   err,
		}
	}
	if errors.Is(err, changesource.ErrRecopyRequired) {
		return &NeedsAttentionError{
			Code:    CodeRecopyRequired,
			Message: "replication slot is missing or invalidated; re-copy is required",
			Hint:    "Re-create the slot and run an initial copy.",
			Cause:   err,
		}
	}
	if errors.Is(err, logical.ErrTransactionTooLarge) {
		return &NeedsAttentionError{
			Code:    CodeTransactionTooLarge,
			Message: "source transaction exceeded the in-memory buffer limit",
			Hint:    "Break large bulk writes into smaller transactions on the source or re-copy after completion.",
			Cause:   err,
		}
	}
	return err
}

// ApplyTransaction buffers a committed source transaction, or applies a large
// one (or a chunk without End) in BatchSize slices. The checkpoint advances
// only after the target commits the end of the source transaction.
func (a *Applier) ApplyTransaction(ctx context.Context, tx changesource.Transaction) error {
	if len(tx.Changes) == 0 {
		return nil
	}
	if len(tx.Changes) > a.cfg.BatchSize || tx.End == "" {
		if err := a.Flush(ctx); err != nil {
			return err
		}
		for start := 0; start < len(tx.Changes); start += a.cfg.BatchSize {
			end := min(start+a.cfg.BatchSize, len(tx.Changes))
			var cp changesource.Checkpoint
			if end == len(tx.Changes) {
				cp = tx.End
			}
			if err := a.applySlice(ctx, tx.Changes[start:end], cp, tx.CommitTime); err != nil {
				return err
			}
		}
		return nil
	}

	a.pending = append(a.pending, tx.Changes...)
	a.pendingEnd = tx.End
	a.pendingCommitTime = tx.CommitTime
	if len(a.pending) >= a.cfg.BatchSize {
		return a.Flush(ctx)
	}
	return nil
}

// Flush commits all pending complete source transactions in a single target
// transaction and advances the checkpoint afterwards.
func (a *Applier) Flush(ctx context.Context) error {
	if len(a.pending) == 0 {
		return nil
	}
	changes := a.pending
	end := a.pendingEnd
	commitTime := a.pendingCommitTime
	a.pending = a.pending[:0]
	a.pendingEnd = ""
	a.pendingCommitTime = time.Time{}
	return a.applySlice(ctx, changes, end, commitTime)
}

func (a *Applier) applySlice(ctx context.Context, changes []changesource.Change, commitEnd changesource.Checkpoint, commitTime time.Time) error {
	tx, err := a.cfg.TargetConn.Begin(ctx)
	if err != nil {
		return fmt.Errorf("syncpg: begin target tx: %w", err)
	}
	defer rollbackPGX(tx)

	type batchItem struct {
		isDelete bool
		table    string
	}
	batch := &pgx.Batch{}
	var batchMeta []batchItem
	var appliedInTx, skippedInTx uint64

	flushBatch := func() error {
		if batch.Len() == 0 {
			return nil
		}
		br := tx.SendBatch(ctx, batch)
		for _, item := range batchMeta {
			tag, err := br.Exec()
			if err != nil {
				_ = br.Close()
				return a.classifyWriteError(err)
			}
			if item.isDelete {
				if tag.RowsAffected() > 0 {
					appliedInTx++
				} else {
					a.log.Debug("syncpg delete affected 0 target rows", "table", item.table)
				}
			}
		}
		if err := br.Close(); err != nil {
			return a.classifyWriteError(err)
		}
		batch = &pgx.Batch{}
		batchMeta = batchMeta[:0]
		return nil
	}

	for _, ch := range changes {
		srcTbl := normTable(ch.Table)
		rt, ok := a.bySrc[srcTbl]
		if !ok {
			return &NeedsAttentionError{
				Code:    CodeSchemaDrift,
				Message: fmt.Sprintf("received change for unmapped source table %s.%s", srcTbl.Schema, srcTbl.Name),
				Hint:    "Run a schema diff or check publication settings before resuming.",
				Cause:   changesource.ErrSchemaDrift,
			}
		}

		switch ch.Op {
		case changesource.OpInsert:
			batch.Queue(a.upsert[srcTbl], upsertArgs(rt, ch.Row)...)
			batchMeta = append(batchMeta, batchItem{})
			appliedInTx++

		case changesource.OpUpdate:
			if len(ch.UnchangedColumns) == 0 && !keyChanged(rt, ch.Key, ch.Row) {
				batch.Queue(a.upsert[srcTbl], upsertArgs(rt, ch.Row)...)
				batchMeta = append(batchMeta, batchItem{})
				appliedInTx++
				continue
			}
			// Flush queued batch first so partial/TOAST updates preserve strict commit order.
			if err := flushBatch(); err != nil {
				return err
			}
			if err := a.applySpecialUpdate(ctx, tx, rt, ch); err != nil {
				return err
			}
			appliedInTx++

		case changesource.OpDelete:
			if !a.cfg.ReplayDeletes {
				skippedInTx++
				continue
			}
			batch.Queue(a.delSQL[srcTbl], keyArgs(rt, ch.Key)...)
			batchMeta = append(batchMeta, batchItem{isDelete: true, table: rt.Target.Schema + "." + rt.Target.Name})

		case changesource.OpTruncate:
			if !a.cfg.ReplayDeletes {
				skippedInTx++
				continue
			}
			if err := flushBatch(); err != nil {
				return err
			}
			qTarget := sqldialect.Postgres.QualifyTable(rt.Target.Schema, rt.Target.Name)
			if _, err := tx.Exec(ctx, "TRUNCATE TABLE "+qTarget); err != nil {
				return a.classifyWriteError(err)
			}
			appliedInTx++
		}
	}

	if err := flushBatch(); err != nil {
		return err
	}
	if err := tx.Commit(ctx); err != nil {
		return a.classifyWriteError(err)
	}

	now := time.Now()
	if commitEnd != "" {
		if a.cfg.Checkpoints != nil {
			if err := a.cfg.Checkpoints.Save(ctx, commitEnd, now); err != nil {
				return fmt.Errorf("syncpg: save checkpoint: %w", err)
			}
		}
		if a.cfg.Ack != nil {
			if err := a.cfg.Ack(ctx, commitEnd); err != nil {
				return fmt.Errorf("syncpg: acknowledge checkpoint: %w", err)
			}
		}
	}

	a.statsMu.Lock()
	a.stats.Applied += appliedInTx
	a.stats.SkippedDeletes += skippedInTx
	if commitEnd != "" {
		a.stats.LastCheckpoint = commitEnd
	}
	if !commitTime.IsZero() {
		a.stats.LastLag = now.Sub(commitTime)
	}
	a.statsMu.Unlock()
	return nil
}

func (a *Applier) applySpecialUpdate(ctx context.Context, tx pgx.Tx, rt *ResolvedTable, ch changesource.Change) error {
	unchanged := make(map[string]bool, len(ch.UnchangedColumns))
	for _, col := range ch.UnchangedColumns {
		unchanged[col] = true
	}

	setCols := make([]string, 0, len(rt.Columns))
	args := make([]any, 0, len(rt.Columns)+len(rt.SourceKeyColumns))
	for _, cm := range rt.Columns {
		if unchanged[cm.SourceName] {
			continue
		}
		val, present := ch.Row[cm.SourceName]
		if !present {
			continue
		}
		args = append(args, val)
		setCols = append(setCols, fmt.Sprintf("%s = $%d", sqldialect.Postgres.QuoteIdent(cm.TargetName), len(args)))
	}

	if len(setCols) > 0 {
		whereParts := make([]string, len(rt.TargetKeyColumns))
		for i, sk := range rt.SourceKeyColumns {
			args = append(args, ch.Key[sk])
			whereParts[i] = fmt.Sprintf("%s = $%d", sqldialect.Postgres.QuoteIdent(rt.TargetKeyColumns[i]), len(args))
		}
		qTarget := sqldialect.Postgres.QualifyTable(rt.Target.Schema, rt.Target.Name)
		updSQL := fmt.Sprintf("UPDATE %s SET %s WHERE %s", qTarget, strings.Join(setCols, ", "), strings.Join(whereParts, " AND "))
		tag, err := tx.Exec(ctx, updSQL, args...)
		if err != nil {
			return a.classifyWriteError(err)
		}
		if tag.RowsAffected() > 0 {
			return nil
		}
	}

	// Target row is missing. If TOAST columns were omitted, fetch the full row from source.
	if len(ch.UnchangedColumns) > 0 {
		if a.cfg.SourceConn == nil {
			return fmt.Errorf("syncpg: target row missing on %s and SourceConn is nil for TOAST fetch", rt.Target.Name)
		}
		fullRow, found, err := a.fetchSourceRow(ctx, rt, ch.Row)
		if err != nil {
			return err
		}
		if !found {
			return nil
		}
		if _, err := tx.Exec(ctx, a.upsert[normTable(rt.Source)], upsertArgs(rt, fullRow)...); err != nil {
			return a.classifyWriteError(err)
		}
		return nil
	}

	if _, err := tx.Exec(ctx, a.upsert[normTable(rt.Source)], upsertArgs(rt, ch.Row)...); err != nil {
		return a.classifyWriteError(err)
	}
	return nil
}

func (a *Applier) fetchSourceRow(ctx context.Context, rt *ResolvedTable, newRow map[string]any) (map[string]any, bool, error) {
	srcArgs := keyArgs(rt, newRow)
	rows, err := a.cfg.SourceConn.Query(ctx, a.fetchBy[normTable(rt.Source)], srcArgs...)
	if err != nil {
		return nil, false, fmt.Errorf("syncpg: fetch source row for %s: %w", rt.Source.Name, err)
	}
	defer rows.Close()

	if !rows.Next() {
		if err := rows.Err(); err != nil {
			return nil, false, fmt.Errorf("syncpg: read source row for %s: %w", rt.Source.Name, err)
		}
		return nil, false, nil
	}
	vals, err := rows.Values()
	if err != nil {
		return nil, false, fmt.Errorf("syncpg: scan source row for %s: %w", rt.Source.Name, err)
	}
	if err := rows.Err(); err != nil {
		return nil, false, fmt.Errorf("syncpg: finish source row for %s: %w", rt.Source.Name, err)
	}
	out := make(map[string]any, len(rt.SourceColumns))
	for i, col := range rt.SourceColumns {
		out[col] = vals[i]
	}
	return out, true, nil
}

func (a *Applier) classifyWriteError(err error) error {
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) {
		if pgErr.Code == "23505" && !a.cfg.ReplayDeletes {
			return &NeedsAttentionError{
				Code:    CodeUniqueViolationReplayOff,
				Message: "unique constraint violation on target while replay_deletes is off",
				Hint:    "Turn on replay deletes, or run a data diff with deletes.",
				Cause:   err,
			}
		}
		return fmt.Errorf("syncpg: target write failed (SQLSTATE %s): %w", pgErr.Code, &pgconn.PgError{Code: pgErr.Code})
	}
	return fmt.Errorf("syncpg: target write failed: %w", err)
}

func upsertArgs(rt *ResolvedTable, row map[string]any) []any {
	args := make([]any, len(rt.SourceColumns))
	for i, sc := range rt.SourceColumns {
		args[i] = row[sc]
	}
	return args
}

func keyArgs(rt *ResolvedTable, key map[string]any) []any {
	args := make([]any, len(rt.SourceKeyColumns))
	for i, sk := range rt.SourceKeyColumns {
		args[i] = key[sk]
	}
	return args
}

func keyChanged(rt *ResolvedTable, oldKey, newRow map[string]any) bool {
	if len(oldKey) == 0 {
		return false
	}
	for _, sk := range rt.SourceKeyColumns {
		ov, ok1 := oldKey[sk]
		nv, ok2 := newRow[sk]
		if !ok1 || !ok2 {
			continue
		}
		if fmt.Sprint(ov) != fmt.Sprint(nv) {
			return true
		}
	}
	return false
}

func buildUpsertSQL(rt *ResolvedTable) string {
	cols := make([]string, len(rt.TargetColumns))
	placeholders := make([]string, len(rt.TargetColumns))
	isKey := make(map[string]bool, len(rt.TargetKeyColumns))
	for _, k := range rt.TargetKeyColumns {
		isKey[k] = true
	}

	var updates []string
	for i, tc := range rt.TargetColumns {
		qc := sqldialect.Postgres.QuoteIdent(tc)
		cols[i] = qc
		placeholders[i] = fmt.Sprintf("$%d", i+1)
		if !isKey[tc] {
			updates = append(updates, fmt.Sprintf("%s = EXCLUDED.%s", qc, qc))
		}
	}

	conflictCols := make([]string, len(rt.TargetKeyColumns))
	for i, k := range rt.TargetKeyColumns {
		conflictCols[i] = sqldialect.Postgres.QuoteIdent(k)
	}

	override := ""
	if rt.HasAlwaysIdentity {
		override = "OVERRIDING SYSTEM VALUE "
	}
	action := "DO NOTHING"
	if len(updates) > 0 {
		action = "DO UPDATE SET " + strings.Join(updates, ", ")
	}
	return fmt.Sprintf("INSERT INTO %s (%s) %sVALUES (%s) ON CONFLICT (%s) %s",
		sqldialect.Postgres.QualifyTable(rt.Target.Schema, rt.Target.Name),
		strings.Join(cols, ", "),
		override,
		strings.Join(placeholders, ", "),
		strings.Join(conflictCols, ", "),
		action,
	)
}

func buildDeleteSQL(rt *ResolvedTable) string {
	parts := make([]string, len(rt.TargetKeyColumns))
	for i, k := range rt.TargetKeyColumns {
		parts[i] = fmt.Sprintf("%s = $%d", sqldialect.Postgres.QuoteIdent(k), i+1)
	}
	return fmt.Sprintf("DELETE FROM %s WHERE %s",
		sqldialect.Postgres.QualifyTable(rt.Target.Schema, rt.Target.Name),
		strings.Join(parts, " AND "),
	)
}

func buildFetchByKeySQL(rt *ResolvedTable) string {
	cols := make([]string, len(rt.SourceColumns))
	for i, c := range rt.SourceColumns {
		cols[i] = sqldialect.Postgres.QuoteIdent(c)
	}
	where := make([]string, len(rt.SourceKeyColumns))
	for i, k := range rt.SourceKeyColumns {
		where[i] = fmt.Sprintf("%s = $%d", sqldialect.Postgres.QuoteIdent(k), i+1)
	}
	return fmt.Sprintf("SELECT %s FROM %s WHERE %s",
		strings.Join(cols, ", "),
		sqldialect.Postgres.QualifyTable(rt.Source.Schema, rt.Source.Name),
		strings.Join(where, " AND "),
	)
}
