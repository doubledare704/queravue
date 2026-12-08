package tasks

import (
	"context"
	"database/sql"
	"fmt"
	"strings"
	"time"
)

const pruneSizeBatch = 50
const pruneLogBatch = 8

func (s *RunStore) deleteOrphanLogs(ctx context.Context) error {
	if _, err := s.db.ExecContext(ctx, `DELETE FROM log_lines WHERE run_id NOT IN (SELECT id FROM runs)`); err != nil {
		return fmt.Errorf("tasks: delete orphan logs: %w", err)
	}
	return nil
}

// Prune applies the retention rules and returns how many runs were removed.
func (s *RunStore) Prune(ctx context.Context, keep Retention, now time.Time) (int, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	const finished = `status NOT IN ('queued','running')`
	removed := 0
	if keep.PerJob > 0 {
		res, err := s.db.ExecContext(ctx, `DELETE FROM runs WHERE seq IN (
 SELECT seq FROM (SELECT seq, ROW_NUMBER() OVER (PARTITION BY job_id ORDER BY seq DESC) AS rn FROM runs WHERE `+finished+`) WHERE rn>?)`, keep.PerJob)
		if err != nil {
			return 0, fmt.Errorf("tasks: prune by count: %w", err)
		}
		n, _ := res.RowsAffected()
		removed += int(n)
	}
	if keep.MaxAge > 0 {
		cutoff := now.Add(-keep.MaxAge).UnixMilli()
		res, err := s.db.ExecContext(ctx, `DELETE FROM runs WHERE `+finished+` AND MAX(finished_ms, scheduled_ms)<?`, cutoff)
		if err != nil {
			return 0, fmt.Errorf("tasks: prune by age: %w", err)
		}
		n, _ := res.RowsAffected()
		removed += int(n)
	}
	if err := s.deleteOrphanLogs(ctx); err != nil {
		return removed, err
	}
	n, err := s.pruneBySize(ctx, keep.MaxBytes)
	return removed + n, err
}

func (s *RunStore) usedBytes(ctx context.Context) (int64, error) {
	var pages, free, size int64
	err := s.db.QueryRowContext(ctx, `SELECT (SELECT page_count FROM pragma_page_count), (SELECT freelist_count FROM pragma_freelist_count), (SELECT page_size FROM pragma_page_size)`).Scan(&pages, &free, &size)
	if err != nil {
		return 0, fmt.Errorf("tasks: measure tasks.db: %w", err)
	}
	return (pages - free) * size, nil
}

// pruneBySize drops the logs of the oldest runs first, then the oldest runs.
func (s *RunStore) pruneBySize(ctx context.Context, maxBytes int64) (int, error) {
	if maxBytes <= 0 {
		return 0, nil
	}
	removed := 0
	for range 10000 {
		used, err := s.usedBytes(ctx)
		if err != nil || used <= maxBytes {
			return removed, err
		}
		n, more, err := s.pruneSizeStep(ctx, used-maxBytes)
		removed += n
		if err != nil || !more {
			return removed, err
		}
	}
	return removed, nil
}

func (s *RunStore) pruneSizeStep(ctx context.Context, excess int64) (int, bool, error) {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return 0, false, fmt.Errorf("tasks: begin prune by size: %w", err)
	}
	defer func() { _ = tx.Rollback() }()
	withLogs := true
	ids, err := oldestFinishedLogsBatch(ctx, tx, pruneLogBatch, excess)
	if err == nil && len(ids) == 0 {
		withLogs = false
		ids, err = oldestFinishedRuns(ctx, tx, pruneSizeBatch)
	}
	if err != nil {
		return 0, false, err
	}
	if len(ids) == 0 {
		return 0, false, nil
	}
	marks := strings.TrimSuffix(strings.Repeat("?,", len(ids)), ",")
	args := make([]any, len(ids))
	for i, id := range ids {
		args[i] = id
	}
	table, column := "runs", "id"
	if withLogs {
		table, column = "log_lines", "run_id"
	}
	res, err := tx.ExecContext(ctx, `DELETE FROM `+table+` WHERE `+column+` IN (`+marks+`)`, args...) //nolint:gosec // table and column are constants
	if err != nil {
		return 0, false, fmt.Errorf("tasks: prune by size: %w", err)
	}
	if err := tx.Commit(); err != nil {
		return 0, false, fmt.Errorf("tasks: commit prune by size: %w", err)
	}
	if withLogs {
		return 0, true, nil
	}
	n, _ := res.RowsAffected()
	return int(n), true, nil
}

func oldestFinishedLogsBatch(ctx context.Context, tx *sql.Tx, limit int, targetBytes int64) ([]string, error) {
	rows, err := tx.QueryContext(ctx, `SELECT r.id, COALESCE((SELECT SUM(CASE WHEN LENGTH(l.message)>900 THEN ((LENGTH(l.message)+4095)/4096)*4096 ELSE LENGTH(l.message)+64 END) FROM log_lines l WHERE l.run_id=r.id), 0)
 FROM runs r
 WHERE r.status NOT IN ('queued','running') AND EXISTS (SELECT 1 FROM log_lines l WHERE l.run_id=r.id)
 ORDER BY r.seq LIMIT ?`, limit)
	if err != nil {
		return nil, fmt.Errorf("tasks: oldest runs: %w", err)
	}
	defer func() { _ = rows.Close() }()
	var ids []string
	var total int64
	for rows.Next() {
		var id string
		var approx int64
		if err := rows.Scan(&id, &approx); err != nil {
			return nil, fmt.Errorf("tasks: scan run id: %w", err)
		}
		ids = append(ids, id)
		total += approx
		if total >= targetBytes {
			break
		}
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("tasks: oldest runs: %w", err)
	}
	return ids, nil
}

func oldestFinishedRuns(ctx context.Context, tx *sql.Tx, limit int) ([]string, error) {
	rows, err := tx.QueryContext(ctx, `SELECT id FROM runs WHERE status NOT IN ('queued','running') ORDER BY seq LIMIT ?`, limit)
	if err != nil {
		return nil, fmt.Errorf("tasks: oldest runs: %w", err)
	}
	defer func() { _ = rows.Close() }()
	var ids []string
	for rows.Next() {
		var id string
		if err := rows.Scan(&id); err != nil {
			return nil, fmt.Errorf("tasks: scan run id: %w", err)
		}
		ids = append(ids, id)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("tasks: oldest runs: %w", err)
	}
	return ids, nil
}
