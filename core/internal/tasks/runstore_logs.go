package tasks

import (
	"context"
	"fmt"
)

// AppendLines stores log lines.
func (s *RunStore) AppendLines(ctx context.Context, runID string, lines []LogLine) error {
	if len(lines) == 0 {
		return nil
	}
	s.mu.Lock()
	defer s.mu.Unlock()
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return fmt.Errorf("tasks: begin log batch: %w", err)
	}
	stmt, err := tx.PrepareContext(ctx, `INSERT OR REPLACE INTO log_lines(run_id,seq,time_ms,level,message) VALUES(?,?,?,?,?)`)
	if err != nil {
		_ = tx.Rollback()
		return fmt.Errorf("tasks: prepare log batch: %w", err)
	}
	defer func() { _ = stmt.Close() }()
	for _, l := range lines {
		if _, err := stmt.ExecContext(ctx, runID, l.Seq, ms(l.Time), int(l.Level), l.Message); err != nil {
			_ = tx.Rollback()
			return fmt.Errorf("tasks: append log line: %w", err)
		}
	}
	if err := tx.Commit(); err != nil {
		return fmt.Errorf("tasks: commit log batch: %w", err)
	}
	return nil
}

// DeleteLines removes lines with after < seq <= through.
func (s *RunStore) DeleteLines(ctx context.Context, runID string, after, through uint64) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, err := s.db.ExecContext(ctx, `DELETE FROM log_lines WHERE run_id=? AND seq>? AND seq<=?`, runID, after, through)
	if err != nil {
		return fmt.Errorf("tasks: trim log: %w", err)
	}
	return nil
}

// Lines returns stored lines with seq >= from, oldest first, at most limit.
func (s *RunStore) Lines(ctx context.Context, runID string, from uint64, limit int) ([]LogLine, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	rows, err := s.db.QueryContext(ctx, `SELECT seq,time_ms,level,message FROM log_lines WHERE run_id=? AND seq>=? ORDER BY seq LIMIT ?`, runID, from, limit)
	if err != nil {
		return nil, fmt.Errorf("tasks: read log: %w", err)
	}
	defer func() { _ = rows.Close() }()
	var lines []LogLine
	for rows.Next() {
		var l LogLine
		var t int64
		var level int
		if err := rows.Scan(&l.Seq, &t, &level, &l.Message); err != nil {
			return nil, fmt.Errorf("tasks: scan log line: %w", err)
		}
		l.Time, l.Level = fromMS(t), Level(level)
		lines = append(lines, l)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("tasks: read log: %w", err)
	}
	return lines, nil
}
