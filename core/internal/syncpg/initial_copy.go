package syncpg

import (
	"context"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strings"
	"sync"
	"sync/atomic"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

const (
	maxCopyWorkers = 4
	copyBatchSize  = 1000
)

// InitialCopy copies every table in waves under the source's exported snapshot
// and advances target sequences past the copied values.
func InitialCopy(
	ctx context.Context,
	src *logical.Source,
	dstCfg *pgx.ConnConfig,
	snap changesource.Snapshot,
	waves []CopyWave,
	log *slog.Logger,
) (uint64, error) {
	if log == nil {
		log = slog.Default()
	}
	var total atomic.Uint64
	var allTables []*ResolvedTable

	for _, w := range waves {
		allTables = append(allTables, w.Tables...)
		if w.DeferConstraints {
			n, err := copyDeferredWave(ctx, src, dstCfg, snap.ReadHandle, w.Tables)
			if err != nil {
				return total.Load(), err
			}
			total.Add(n)
			continue
		}
		n, err := copyParallelWave(ctx, src, dstCfg, snap.ReadHandle, w.Tables, log)
		if err != nil {
			return total.Load(), err
		}
		total.Add(n)
	}

	if len(allTables) > 0 {
		dstConn, err := pgx.ConnectConfig(ctx, dstCfg)
		if err != nil {
			return total.Load(), fmt.Errorf("syncpg: connect target for sequence advance: %w", err)
		}
		defer closePGX(dstConn)
		if err := AdvanceSequences(ctx, dstConn, allTables); err != nil {
			return total.Load(), err
		}
	}
	return total.Load(), nil
}

func copyParallelWave(
	ctx context.Context,
	src *logical.Source,
	dstCfg *pgx.ConnConfig,
	snapshotName string,
	tables []*ResolvedTable,
	log *slog.Logger,
) (uint64, error) {
	if len(tables) == 0 {
		return 0, nil
	}
	if len(tables) == 1 {
		return copyOneTable(ctx, src, dstCfg, snapshotName, tables[0])
	}

	workers := min(maxCopyWorkers, len(tables))
	jobs := make(chan *ResolvedTable, len(tables))
	for _, rt := range tables {
		jobs <- rt
	}
	close(jobs)

	wctx, cancel := context.WithCancel(ctx)
	defer cancel()

	var (
		wg       sync.WaitGroup
		copied   atomic.Uint64
		errMu    sync.Mutex
		firstErr error
	)
	setErr := func(err error) {
		errMu.Lock()
		if firstErr == nil {
			firstErr = err
			cancel()
		}
		errMu.Unlock()
	}

	for range workers {
		wg.Add(1)
		go func() {
			defer wg.Done()
			defer func() {
				if r := recover(); r != nil {
					log.Error("syncpg initial copy panic", "panic", r, "stack", string(debug.Stack()))
					crashreport.Record("syncpg initial copy panic", r)
					setErr(fmt.Errorf("syncpg: initial copy panic: %v", r))
				}
			}()
			for rt := range jobs {
				if wctx.Err() != nil {
					return
				}
				n, err := copyOneTable(wctx, src, dstCfg, snapshotName, rt)
				if err != nil {
					setErr(err)
					return
				}
				copied.Add(n)
			}
		}()
	}
	wg.Wait()
	if firstErr != nil {
		return copied.Load(), firstErr
	}
	return copied.Load(), nil
}

func copyOneTable(
	ctx context.Context,
	src *logical.Source,
	dstCfg *pgx.ConnConfig,
	snapshotName string,
	rt *ResolvedTable,
) (uint64, error) {
	srcConn, err := src.OpenSQLConn(ctx)
	if err != nil {
		return 0, err
	}
	defer closePGX(srcConn)

	dstConn, err := pgx.ConnectConfig(ctx, dstCfg)
	if err != nil {
		return 0, fmt.Errorf("syncpg: connect target: %w", err)
	}
	defer closePGX(dstConn)

	srcTx, err := srcConn.BeginTx(ctx, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly})
	if err != nil {
		return 0, fmt.Errorf("syncpg: begin snapshot tx: %w", err)
	}
	defer rollbackPGX(srcTx)

	if snapshotName != "" {
		if _, err := srcTx.Exec(ctx, "SET TRANSACTION SNAPSHOT "+quoteLiteral(snapshotName)); err != nil {
			return 0, fmt.Errorf("syncpg: set transaction snapshot: %w", err)
		}
	}

	dstTx, err := dstConn.Begin(ctx)
	if err != nil {
		return 0, fmt.Errorf("syncpg: begin target copy tx: %w", err)
	}
	defer rollbackPGX(dstTx)

	n, err := streamCopy(ctx, srcTx, dstTx, rt)
	if err != nil {
		return 0, err
	}
	if err := dstTx.Commit(ctx); err != nil {
		return 0, fmt.Errorf("syncpg: commit target copy: %w", err)
	}
	if err := srcTx.Commit(ctx); err != nil {
		return 0, fmt.Errorf("syncpg: commit source snapshot tx: %w", err)
	}
	return n, nil
}

func copyDeferredWave(
	ctx context.Context,
	src *logical.Source,
	dstCfg *pgx.ConnConfig,
	snapshotName string,
	tables []*ResolvedTable,
) (uint64, error) {
	srcConn, err := src.OpenSQLConn(ctx)
	if err != nil {
		return 0, err
	}
	defer closePGX(srcConn)

	dstConn, err := pgx.ConnectConfig(ctx, dstCfg)
	if err != nil {
		return 0, fmt.Errorf("syncpg: connect target: %w", err)
	}
	defer closePGX(dstConn)

	srcTx, err := srcConn.BeginTx(ctx, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly})
	if err != nil {
		return 0, fmt.Errorf("syncpg: begin snapshot tx: %w", err)
	}
	defer rollbackPGX(srcTx)

	if snapshotName != "" {
		if _, err := srcTx.Exec(ctx, "SET TRANSACTION SNAPSHOT "+quoteLiteral(snapshotName)); err != nil {
			return 0, fmt.Errorf("syncpg: set transaction snapshot: %w", err)
		}
	}

	dstTx, err := dstConn.Begin(ctx)
	if err != nil {
		return 0, fmt.Errorf("syncpg: begin deferred copy tx: %w", err)
	}
	defer rollbackPGX(dstTx)

	if _, err := dstTx.Exec(ctx, "SET CONSTRAINTS ALL DEFERRED"); err != nil {
		return 0, fmt.Errorf("syncpg: defer constraints: %w", err)
	}

	var total uint64
	for _, rt := range tables {
		n, err := streamCopy(ctx, srcTx, dstTx, rt)
		if err != nil {
			return total, err
		}
		total += n
	}

	if err := dstTx.Commit(ctx); err != nil {
		return total, fmt.Errorf("syncpg: commit deferred copy: %w", err)
	}
	if err := srcTx.Commit(ctx); err != nil {
		return total, fmt.Errorf("syncpg: commit snapshot tx: %w", err)
	}
	return total, nil
}

func streamCopy(ctx context.Context, srcTx, dstTx pgx.Tx, rt *ResolvedTable) (uint64, error) {
	selectSQL := buildSelectSQL(rt)
	rows, err := srcTx.Query(ctx, selectSQL)
	if err != nil {
		return 0, fmt.Errorf("syncpg: select %s: %w", rt.Source.Name, err)
	}
	defer rows.Close()

	dstIdent := pgx.Identifier{rt.Target.Schema, rt.Target.Name}
	batch := make([][]any, 0, copyBatchSize)
	var total uint64

	flush := func() error {
		if len(batch) == 0 {
			return nil
		}
		n, err := dstTx.CopyFrom(ctx, dstIdent, rt.TargetColumns, pgx.CopyFromRows(batch))
		if err != nil {
			return fmt.Errorf("syncpg: copy into %s: %w", rt.Target.Name, err)
		}
		total += uint64(n) //nolint:gosec // CopyFrom count is non-negative
		batch = batch[:0]
		return nil
	}

	for rows.Next() {
		vals, err := rows.Values()
		if err != nil {
			return total, fmt.Errorf("syncpg: scan %s: %w", rt.Source.Name, err)
		}
		batch = append(batch, vals)
		if len(batch) >= copyBatchSize {
			if err := flush(); err != nil {
				return total, err
			}
		}
	}
	if err := rows.Err(); err != nil {
		return total, fmt.Errorf("syncpg: iterate %s: %w", rt.Source.Name, err)
	}
	if err := flush(); err != nil {
		return total, err
	}
	return total, nil
}

// AdvanceSequences moves serial and identity sequences on target tables past
// the maximum copied column value.
func AdvanceSequences(ctx context.Context, dstConn *pgx.Conn, tables []*ResolvedTable) error {
	for _, rt := range tables {
		if len(rt.SequenceColumns) == 0 {
			continue
		}
		qTable := sqldialect.Postgres.QualifyTable(rt.Target.Schema, rt.Target.Name)
		for _, col := range rt.SequenceColumns {
			var seqName *string
			if err := dstConn.QueryRow(ctx, "SELECT pg_get_serial_sequence($1, $2)", qTable, col).Scan(&seqName); err != nil {
				return fmt.Errorf("syncpg: lookup sequence for %s.%s: %w", rt.Target.Name, col, err)
			}
			if seqName == nil || *seqName == "" {
				continue
			}
			qCol := sqldialect.Postgres.QuoteIdent(col)
			qSQL := fmt.Sprintf("SELECT setval($1::regclass, COALESCE((SELECT MAX(%s) FROM %s), 1), (SELECT EXISTS (SELECT 1 FROM %s)))", qCol, qTable, qTable)
			if _, err := dstConn.Exec(ctx, qSQL, *seqName); err != nil {
				return fmt.Errorf("syncpg: advance sequence for %s.%s: %w", rt.Target.Name, col, err)
			}
		}
	}
	return nil
}

func buildSelectSQL(rt *ResolvedTable) string {
	quoted := make([]string, len(rt.SourceColumns))
	for i, c := range rt.SourceColumns {
		quoted[i] = sqldialect.Postgres.QuoteIdent(c)
	}
	return fmt.Sprintf("SELECT %s FROM %s",
		strings.Join(quoted, ", "),
		sqldialect.Postgres.QualifyTable(rt.Source.Schema, rt.Source.Name))
}

func quoteLiteral(s string) string {
	return "'" + strings.ReplaceAll(s, "'", "''") + "'"
}

func rollbackPGX(tx pgx.Tx) {
	ctx, cancel := context.WithTimeout(context.Background(), cleanupTimeout)
	defer cancel()
	_ = tx.Rollback(ctx)
}
