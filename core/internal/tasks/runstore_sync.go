package tasks

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"time"

	"github.com/doubledare704/queravue/core/internal/changesource"
)

// SyncCheckpoints binds a resume position to one job and mapping.
type SyncCheckpoints struct {
	store    *RunStore
	jobID    string
	specHash string
}

// Checkpoints returns the store scoped to one sync definition.
func (s *RunStore) Checkpoints(jobID, specHash string) SyncCheckpoints {
	return SyncCheckpoints{store: s, jobID: jobID, specHash: specHash}
}

// Save records a target-committed source position.
func (c SyncCheckpoints) Save(ctx context.Context, cp changesource.Checkpoint, at time.Time) error {
	res, err := c.store.db.ExecContext(ctx, `INSERT INTO sync_checkpoints(job_id,spec_hash,position,committed_ms) VALUES(?,?,?,?)
ON CONFLICT(job_id) DO UPDATE SET position=excluded.position, committed_ms=excluded.committed_ms
WHERE sync_checkpoints.spec_hash=excluded.spec_hash`, c.jobID, c.specHash, cp, ms(at))
	if err != nil {
		return fmt.Errorf("tasks: save sync checkpoint: %w", err)
	}
	n, err := res.RowsAffected()
	if err != nil {
		return fmt.Errorf("tasks: verify sync checkpoint: %w", err)
	}
	if n == 0 {
		return changesource.ErrRecopyRequired
	}
	return nil
}

// Read returns the committed position and when it was recorded.
func (c SyncCheckpoints) Read(ctx context.Context) (changesource.Checkpoint, time.Time, error) {
	var position changesource.Checkpoint
	var savedHash string
	var committedMS int64
	err := c.store.db.QueryRowContext(ctx, `SELECT spec_hash,position,committed_ms FROM sync_checkpoints WHERE job_id=?`, c.jobID).Scan(&savedHash, &position, &committedMS)
	if errors.Is(err, sql.ErrNoRows) {
		return "", time.Time{}, nil
	}
	if err != nil {
		return "", time.Time{}, fmt.Errorf("tasks: read sync checkpoint: %w", err)
	}
	if c.specHash != savedHash {
		return "", time.Time{}, changesource.ErrRecopyRequired
	}
	return position, fromMS(committedMS), nil
}

// Load returns the committed source position for replay.
func (c SyncCheckpoints) Load(ctx context.Context) (changesource.Checkpoint, error) {
	position, _, err := c.Read(ctx)
	return position, err
}

func (c SyncCheckpoints) copyPosition(ctx context.Context) (changesource.Checkpoint, error) {
	var hash string
	var position changesource.Checkpoint
	err := c.store.db.QueryRowContext(ctx, `SELECT spec_hash,position FROM sync_copy_positions WHERE job_id=?`, c.jobID).Scan(&hash, &position)
	if errors.Is(err, sql.ErrNoRows) {
		return "", nil
	}
	if err != nil {
		return "", fmt.Errorf("tasks: read initial sync position: %w", err)
	}
	if hash != c.specHash {
		return "", changesource.ErrRecopyRequired
	}
	return position, nil
}

func (c SyncCheckpoints) startCopy(ctx context.Context, position changesource.Checkpoint) error {
	_, err := c.store.db.ExecContext(ctx, `INSERT INTO sync_copy_positions(job_id,spec_hash,position) VALUES(?,?,?)`, c.jobID, c.specHash, position)
	if err != nil {
		return fmt.Errorf("tasks: record initial sync position: %w", err)
	}
	return nil
}

// ClaimSyncSlot records intent before PostgreSQL resources are created.
func (s *RunStore) ClaimSyncSlot(ctx context.Context, jobID, sourceID, handle string) error {
	result, err := s.db.ExecContext(ctx, `INSERT INTO sync_slots(source_id, handle, job_id) VALUES(?,?,?)
ON CONFLICT(source_id,handle) DO UPDATE SET job_id=excluded.job_id WHERE sync_slots.job_id=excluded.job_id`, sourceID, handle, jobID)
	if err != nil {
		return fmt.Errorf("tasks: claim sync slot: %w", err)
	}
	n, err := result.RowsAffected()
	if err != nil {
		return fmt.Errorf("tasks: verify sync slot: %w", err)
	}
	if n == 0 {
		return errors.New("tasks: another job or an orphan record holds this slot")
	}
	return nil
}

func (s *RunStore) syncSlot(ctx context.Context, jobID string) (sourceID, handle string, err error) {
	err = s.db.QueryRowContext(ctx, `SELECT source_id, handle FROM sync_slots WHERE job_id=?`, jobID).Scan(&sourceID, &handle)
	if errors.Is(err, sql.ErrNoRows) {
		return "", "", nil
	}
	if err != nil {
		return "", "", fmt.Errorf("tasks: read sync slot: %w", err)
	}
	return sourceID, handle, nil
}

func (s *RunStore) forgetSync(ctx context.Context, jobID string, orphan bool) error {
	tx, err := s.db.BeginTx(ctx, nil)
	if err != nil {
		return fmt.Errorf("tasks: update sync resources: %w", err)
	}
	defer func() { _ = tx.Rollback() }()
	query := `DELETE FROM sync_slots WHERE job_id=?`
	if orphan {
		query = `UPDATE sync_slots SET job_id=NULL WHERE job_id=?`
	}
	if _, err := tx.ExecContext(ctx, query, jobID); err != nil {
		return fmt.Errorf("tasks: update sync resources: %w", err)
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM sync_checkpoints WHERE job_id=?`, jobID); err != nil {
		return fmt.Errorf("tasks: update sync resources: %w", err)
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM sync_copy_positions WHERE job_id=?`, jobID); err != nil {
		return fmt.Errorf("tasks: update sync resources: %w", err)
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM sync_attention WHERE job_id=?`, jobID); err != nil {
		return fmt.Errorf("tasks: clear sync attention: %w", err)
	}
	if _, err := tx.ExecContext(ctx, `DELETE FROM sync_slot_reminders WHERE job_id=?`, jobID); err != nil {
		return fmt.Errorf("tasks: clear sync slot reminder: %w", err)
	}
	if err := tx.Commit(); err != nil {
		return fmt.Errorf("tasks: commit sync cleanup: %w", err)
	}
	return nil
}

// ForgetOrphan removes the record of an orphan that is gone from the source.
func (s *RunStore) ForgetOrphan(ctx context.Context, sourceID, handle string) error {
	if _, err := s.db.ExecContext(ctx, `DELETE FROM sync_slots WHERE source_id=? AND handle=? AND job_id IS NULL`, sourceID, handle); err != nil {
		return fmt.Errorf("tasks: forget orphan: %w", err)
	}
	return nil
}

// ListOrphans includes cleanup failures recorded for the saved source.
func (s *RunStore) ListOrphans(ctx context.Context, sourceID string) ([]string, error) {
	rows, err := s.db.QueryContext(ctx, `SELECT handle FROM sync_slots WHERE source_id=? AND job_id IS NULL ORDER BY handle`, sourceID)
	if err != nil {
		return nil, fmt.Errorf("tasks: read possible orphans: %w", err)
	}
	defer func() { _ = rows.Close() }()
	var names []string
	for rows.Next() {
		var name string
		if err := rows.Scan(&name); err != nil {
			return nil, fmt.Errorf("tasks: read possible orphans: %w", err)
		}
		names = append(names, name)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("tasks: iterate orphan rows: %w", err)
	}
	return names, nil
}

func (s *RunStore) saveSyncAttention(ctx context.Context, jobID string, pausedVersion uint64, message string) error {
	_, err := s.db.ExecContext(ctx, `INSERT INTO sync_attention(job_id,paused_version,message) VALUES(?,?,?)
ON CONFLICT(job_id) DO UPDATE SET paused_version=excluded.paused_version,message=excluded.message`, jobID, pausedVersion, message)
	if err != nil {
		return fmt.Errorf("tasks: save sync attention: %w", err)
	}
	return nil
}

func (s *RunStore) syncAttention(ctx context.Context, jobID string, pausedVersion uint64) (string, error) {
	var message string
	err := s.db.QueryRowContext(ctx, `SELECT message FROM sync_attention WHERE job_id=? AND paused_version=?`, jobID, pausedVersion).Scan(&message)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return "", fmt.Errorf("tasks: read sync attention: %w", err)
	}
	return message, nil
}

// slotReminder is the last stopped-slot notice of this job version.
func (s *RunStore) slotReminder(ctx context.Context, jobID string, version uint64) (slotReminder, error) {
	var notifiedMS int64
	var notifiedBytes uint64
	err := s.db.QueryRowContext(ctx, `SELECT notified_ms,notified_bytes FROM sync_slot_reminders WHERE job_id=? AND job_version=?`, jobID, version).Scan(&notifiedMS, &notifiedBytes)
	if errors.Is(err, sql.ErrNoRows) {
		return slotReminder{}, nil
	}
	if err != nil {
		return slotReminder{}, fmt.Errorf("tasks: read sync slot reminder: %w", err)
	}
	return slotReminder{at: fromMS(notifiedMS), bytes: notifiedBytes}, nil
}

func (s *RunStore) saveSlotReminder(ctx context.Context, jobID string, version uint64, at time.Time, retained uint64) error {
	_, err := s.db.ExecContext(ctx, `INSERT INTO sync_slot_reminders(job_id,job_version,notified_ms,notified_bytes) VALUES(?,?,?,?)
ON CONFLICT(job_id) DO UPDATE SET job_version=excluded.job_version,notified_ms=excluded.notified_ms,notified_bytes=excluded.notified_bytes`, jobID, version, ms(at), retained)
	if err != nil {
		return fmt.Errorf("tasks: save sync slot reminder: %w", err)
	}
	return nil
}
