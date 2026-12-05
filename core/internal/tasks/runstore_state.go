package tasks

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
)

// State returns the scheduler memory of a job; ok is false for an unseen job.
func (s *RunStore) State(ctx context.Context, jobID string) (JobState, bool, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	var evaluated int64
	var st JobState
	err := s.db.QueryRowContext(ctx, `SELECT last_evaluated_ms, auth_failures FROM scheduler_state WHERE job_id=?`, jobID).Scan(&evaluated, &st.AuthFailures)
	if errors.Is(err, sql.ErrNoRows) {
		return JobState{}, false, nil
	}
	if err != nil {
		return JobState{}, false, fmt.Errorf("tasks: read scheduler state: %w", err)
	}
	st.LastEvaluated = fromMS(evaluated)
	return st, true, nil
}

// SaveState writes the scheduler memory of a job.
func (s *RunStore) SaveState(ctx context.Context, jobID string, st JobState) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, err := s.db.ExecContext(ctx, `INSERT INTO scheduler_state(job_id,last_evaluated_ms,auth_failures) VALUES(?,?,?)
ON CONFLICT(job_id) DO UPDATE SET last_evaluated_ms=excluded.last_evaluated_ms, auth_failures=excluded.auth_failures`,
		jobID, ms(st.LastEvaluated), st.AuthFailures)
	if err != nil {
		return fmt.Errorf("tasks: save scheduler state: %w", err)
	}
	return nil
}

// DeleteState forgets a deleted job.
func (s *RunStore) DeleteState(ctx context.Context, jobID string) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if _, err := s.db.ExecContext(ctx, `DELETE FROM scheduler_state WHERE job_id=?`, jobID); err != nil {
		return fmt.Errorf("tasks: delete scheduler state: %w", err)
	}
	return nil
}
