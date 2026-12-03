package tasks

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"log/slog"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync"
	"time"

	_ "modernc.org/sqlite" // SQLite driver, as in the history store.

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// RunsFormatVersion is the schema version recorded in tasks.db.
const RunsFormatVersion = 1

// ErrFormatTooNew means tasks.db was written by a newer Queravue.
var ErrFormatTooNew = errors.New("tasks: tasks.db was written by a newer Queravue")

// Retention bounds the history kept in tasks.db (ADR 0030 §13).
type Retention struct {
	PerJob   int
	MaxAge   time.Duration
	MaxBytes int64
}

// DefaultRetention is 100 runs per job, 90 days and 64 MiB.
var DefaultRetention = Retention{PerJob: 100, MaxAge: 90 * 24 * time.Hour, MaxBytes: 64 << 20}

// Run is one stored run. Times are wall-clock; zero means not yet.
type Run struct {
	Seq          int64
	ID           string
	JobID        string
	JobName      string
	Kind         Kind
	Status       Status
	Attempt      int
	Trigger      queravuev1.RunTriggerKind
	ScheduledAt  time.Time
	StartedAt    time.Time
	FinishedAt   time.Time
	Summary      RunSummary
	ErrorKind    ErrorKind
	ErrorMessage string
	Reason       string
	FireKey      string
}

// LogLine is one stored log entry.
type LogLine struct {
	Seq     uint64
	Time    time.Time
	Level   Level
	Message string
}

// JobState is the scheduler's memory of one job.
type JobState struct {
	LastEvaluated time.Time
	AuthFailures  int
}

// RunStore keeps runs, log lines, scheduler state and the notification
// outbox in tasks.db.
type RunStore struct {
	db  *sql.DB
	log *slog.Logger
	mu  sync.Mutex
}

const runsSchema = `
CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS runs (
    seq INTEGER PRIMARY KEY AUTOINCREMENT,
    id TEXT NOT NULL UNIQUE,
    job_id TEXT NOT NULL,
    job_name TEXT NOT NULL,
    kind TEXT NOT NULL,
    status TEXT NOT NULL,
    attempt INTEGER NOT NULL DEFAULT 0,
    trigger_kind INTEGER NOT NULL,
    scheduled_ms INTEGER NOT NULL,
    started_ms INTEGER NOT NULL DEFAULT 0,
    finished_ms INTEGER NOT NULL DEFAULT 0,
    rows_count INTEGER NOT NULL DEFAULT 0,
    bytes_count INTEGER NOT NULL DEFAULT 0,
    statements INTEGER NOT NULL DEFAULT 0,
    output_path TEXT NOT NULL DEFAULT '',
    rows_skipped INTEGER NOT NULL DEFAULT 0,
    error_kind TEXT NOT NULL DEFAULT '',
    error_message TEXT NOT NULL DEFAULT '',
    reason TEXT NOT NULL DEFAULT '',
    fire_key TEXT UNIQUE
);
CREATE INDEX IF NOT EXISTS idx_runs_job ON runs(job_id, seq DESC);
CREATE INDEX IF NOT EXISTS idx_runs_status ON runs(status);
CREATE TABLE IF NOT EXISTS log_lines (
    run_id TEXT NOT NULL,
    seq INTEGER NOT NULL,
    time_ms INTEGER NOT NULL,
    level INTEGER NOT NULL,
    message TEXT NOT NULL,
    PRIMARY KEY (run_id, seq)
) WITHOUT ROWID;
CREATE TABLE IF NOT EXISTS scheduler_state (
    job_id TEXT PRIMARY KEY,
    last_evaluated_ms INTEGER NOT NULL,
    auth_failures INTEGER NOT NULL DEFAULT 0
);
CREATE TABLE IF NOT EXISTS outbox (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    delivery_id TEXT NOT NULL UNIQUE,
    run_id TEXT NOT NULL,
    channel_id TEXT NOT NULL,
    event TEXT NOT NULL,
    payload BLOB NOT NULL,
    status TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0,
    next_attempt_ms INTEGER NOT NULL DEFAULT 0,
    last_http_status INTEGER NOT NULL DEFAULT 0,
    last_attempt_ms INTEGER NOT NULL DEFAULT 0,
    created_ms INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS idx_outbox_due ON outbox(status, next_attempt_ms);
`

// OpenRunStore opens or creates tasks.db at path (":memory:" for tests).
func OpenRunStore(path string, log *slog.Logger) (*RunStore, error) {
	if log == nil {
		log = slog.Default()
	}
	dsn := path
	if path != ":memory:" {
		if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
			return nil, fmt.Errorf("tasks: create state dir: %w", err)
		}
		dsn = path + "?_pragma=busy_timeout(5000)&_pragma=journal_mode(WAL)&_pragma=synchronous(NORMAL)"
	}
	db, err := sql.Open("sqlite", dsn)
	if err != nil {
		return nil, fmt.Errorf("tasks: open tasks.db: %w", err)
	}
	db.SetMaxOpenConns(1)
	s := &RunStore{db: db, log: log}
	if err := s.initialise(); err != nil {
		_ = db.Close()
		return nil, err
	}
	return s, nil
}

func (s *RunStore) initialise() error {
	if _, err := s.db.Exec(`CREATE TABLE IF NOT EXISTS meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)`); err != nil {
		return fmt.Errorf("tasks: init meta: %w", err)
	}
	var stored string
	err := s.db.QueryRow(`SELECT value FROM meta WHERE key='format_version'`).Scan(&stored)
	if err == nil {
		if v, _ := strconv.Atoi(stored); v > RunsFormatVersion {
			return ErrFormatTooNew
		}
	} else if !errors.Is(err, sql.ErrNoRows) {
		return fmt.Errorf("tasks: read format version: %w", err)
	}
	if _, err := s.db.Exec(runsSchema); err != nil {
		return fmt.Errorf("tasks: init schema: %w", err)
	}
	if err := s.addRowsSkippedColumn(); err != nil {
		return err
	}
	if _, err := s.db.Exec(`INSERT OR REPLACE INTO meta(key,value) VALUES('format_version',?)`, strconv.Itoa(RunsFormatVersion)); err != nil {
		return fmt.Errorf("tasks: write format version: %w", err)
	}
	return nil
}

func (s *RunStore) addRowsSkippedColumn() error {
	var present int
	if err := s.db.QueryRow(`SELECT COUNT(*) FROM pragma_table_info('runs') WHERE name='rows_skipped'`).Scan(&present); err != nil {
		return fmt.Errorf("tasks: inspect runs table: %w", err)
	}
	if present > 0 {
		return nil
	}
	if _, err := s.db.Exec(`ALTER TABLE runs ADD COLUMN rows_skipped INTEGER NOT NULL DEFAULT 0`); err != nil {
		return fmt.Errorf("tasks: add rows_skipped: %w", err)
	}
	return nil
}

// Close closes the database.
func (s *RunStore) Close() error {
	if err := s.db.Close(); err != nil {
		return fmt.Errorf("tasks: close tasks.db: %w", err)
	}
	return nil
}

func ms(t time.Time) int64 {
	if t.IsZero() {
		return 0
	}
	return t.UnixMilli()
}

func fromMS(v int64) time.Time {
	if v == 0 {
		return time.Time{}
	}
	return time.UnixMilli(v)
}

// FireKey is the unique identity of a scheduled fire (ADR 0030 §6).
func FireKey(jobID, triggerID string, at time.Time) string {
	return jobID + "|" + triggerID + "|" + strconv.FormatInt(at.UnixMilli(), 10)
}

// InsertRun stores a new run. inserted is false when a run with the same fire
// key already exists, which is how a replayed window creates no duplicate.
func (s *RunStore) InsertRun(ctx context.Context, r Run) (inserted bool, err error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	var fireKey any
	if r.FireKey != "" {
		fireKey = r.FireKey
	}
	res, err := s.db.ExecContext(ctx, `INSERT OR IGNORE INTO runs
(id, job_id, job_name, kind, status, attempt, trigger_kind, scheduled_ms, started_ms, finished_ms,
 rows_count, bytes_count, statements, output_path, rows_skipped, error_kind, error_message, reason, fire_key)
VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`,
		r.ID, r.JobID, r.JobName, string(r.Kind), string(r.Status), r.Attempt, int32(r.Trigger),
		ms(r.ScheduledAt), ms(r.StartedAt), ms(r.FinishedAt),
		r.Summary.Rows, r.Summary.Bytes, r.Summary.Statements, r.Summary.OutputPath, r.Summary.RowsSkipped,
		string(r.ErrorKind), r.ErrorMessage, r.Reason, fireKey)
	if err != nil {
		return false, fmt.Errorf("tasks: insert run: %w", err)
	}
	n, err := res.RowsAffected()
	if err != nil {
		return false, fmt.Errorf("tasks: insert run: %w", err)
	}
	return n > 0, nil
}

// UpdateRun rewrites the mutable fields of a run.
func (s *RunStore) UpdateRun(ctx context.Context, r Run) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	_, err := s.db.ExecContext(ctx, `UPDATE runs SET status=?, attempt=?, started_ms=?, finished_ms=?,
 rows_count=?, bytes_count=?, statements=?, output_path=?, rows_skipped=?, error_kind=?, error_message=?, reason=? WHERE id=?`,
		string(r.Status), r.Attempt, ms(r.StartedAt), ms(r.FinishedAt),
		r.Summary.Rows, r.Summary.Bytes, r.Summary.Statements, r.Summary.OutputPath, r.Summary.RowsSkipped,
		string(r.ErrorKind), r.ErrorMessage, r.Reason, r.ID)
	if err != nil {
		return fmt.Errorf("tasks: update run: %w", err)
	}
	return nil
}

const runColumns = `seq, id, job_id, job_name, kind, status, attempt, trigger_kind, scheduled_ms, started_ms, finished_ms,
 rows_count, bytes_count, statements, output_path, rows_skipped, error_kind, error_message, reason, COALESCE(fire_key,'')`

func scanRun(row interface{ Scan(...any) error }) (Run, error) {
	var r Run
	var kind, status, errKind string
	var trigger int32
	var sched, started, finished int64
	err := row.Scan(&r.Seq, &r.ID, &r.JobID, &r.JobName, &kind, &status, &r.Attempt, &trigger, &sched, &started, &finished,
		&r.Summary.Rows, &r.Summary.Bytes, &r.Summary.Statements, &r.Summary.OutputPath, &r.Summary.RowsSkipped, &errKind, &r.ErrorMessage, &r.Reason, &r.FireKey)
	if err != nil {
		return Run{}, err
	}
	r.Kind, r.Status, r.ErrorKind, r.Trigger = Kind(kind), Status(status), ErrorKind(errKind), queravuev1.RunTriggerKind(trigger)
	r.ScheduledAt, r.StartedAt, r.FinishedAt = fromMS(sched), fromMS(started), fromMS(finished)
	return r, nil
}

// GetRun returns one run.
func (s *RunStore) GetRun(ctx context.Context, id string) (Run, bool, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	r, err := scanRun(s.db.QueryRowContext(ctx, `SELECT `+runColumns+` FROM runs WHERE id=?`, id))
	if errors.Is(err, sql.ErrNoRows) {
		return Run{}, false, nil
	}
	if err != nil {
		return Run{}, false, fmt.Errorf("tasks: get run: %w", err)
	}
	return r, true, nil
}

// RunFilter selects runs, newest first. BeforeSeq 0 starts at the newest.
type RunFilter struct {
	JobID     string
	Statuses  []Status
	Limit     int
	BeforeSeq int64
}

// ListRuns returns up to Limit runs and the cursor for the next page (0 at the end).
func (s *RunStore) ListRuns(ctx context.Context, f RunFilter) ([]Run, int64, error) {
	if f.Limit <= 0 {
		f.Limit = 50
	}
	where, args := []string{"1=1"}, []any{}
	if f.JobID != "" {
		where, args = append(where, "job_id=?"), append(args, f.JobID)
	}
	if f.BeforeSeq > 0 {
		where, args = append(where, "seq<?"), append(args, f.BeforeSeq)
	}
	if len(f.Statuses) > 0 {
		marks := strings.TrimSuffix(strings.Repeat("?,", len(f.Statuses)), ",")
		where = append(where, "status IN ("+marks+")")
		for _, st := range f.Statuses {
			args = append(args, string(st))
		}
	}
	args = append(args, f.Limit+1)
	s.mu.Lock()
	defer s.mu.Unlock()
	rows, err := s.db.QueryContext(ctx, `SELECT `+runColumns+` FROM runs WHERE `+strings.Join(where, " AND ")+` ORDER BY seq DESC LIMIT ?`, args...) //nolint:gosec // only constant fragments and placeholders are joined
	if err != nil {
		return nil, 0, fmt.Errorf("tasks: list runs: %w", err)
	}
	defer func() { _ = rows.Close() }()
	var runs []Run
	for rows.Next() {
		r, err := scanRun(rows)
		if err != nil {
			return nil, 0, fmt.Errorf("tasks: scan run: %w", err)
		}
		runs = append(runs, r)
	}
	if err := rows.Err(); err != nil {
		return nil, 0, fmt.Errorf("tasks: list runs: %w", err)
	}
	var next int64
	if len(runs) > f.Limit {
		runs = runs[:f.Limit]
		next = runs[len(runs)-1].Seq
	}
	return runs, next, nil
}

// ActiveRuns lists queued and running runs.
func (s *RunStore) ActiveRuns(ctx context.Context) ([]Run, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	rows, err := s.db.QueryContext(ctx, `SELECT `+runColumns+` FROM runs WHERE status IN ('queued','running') ORDER BY seq`)
	if err != nil {
		return nil, fmt.Errorf("tasks: active runs: %w", err)
	}
	defer func() { _ = rows.Close() }()
	var runs []Run
	for rows.Next() {
		r, err := scanRun(rows)
		if err != nil {
			return nil, fmt.Errorf("tasks: scan run: %w", err)
		}
		runs = append(runs, r)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("tasks: active runs: %w", err)
	}
	return runs, nil
}

// MarkInterrupted closes runs left queued or running by a core that died.
// Their fires stay used; the user can run the job again.
func (s *RunStore) MarkInterrupted(ctx context.Context, now time.Time) ([]Run, error) {
	stale, err := s.ActiveRuns(ctx)
	if err != nil || len(stale) == 0 {
		return nil, err
	}
	for i := range stale {
		if stale[i].StartedAt.IsZero() {
			stale[i].Reason = "the core stopped before this run started"
		} else {
			stale[i].Reason = "the core stopped while this run was running"
		}
		stale[i].Status = StatusInterrupted
		stale[i].FinishedAt = now
		if err := s.UpdateRun(ctx, stale[i]); err != nil {
			return nil, err
		}
	}
	return stale, nil
}

// DeleteFinishedRuns removes finished runs (of one job, or all) and their logs.
func (s *RunStore) DeleteFinishedRuns(ctx context.Context, jobID string) (int, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	query, args := `DELETE FROM runs WHERE status NOT IN ('queued','running')`, []any{}
	if jobID != "" {
		query, args = query+` AND job_id=?`, append(args, jobID)
	}
	res, err := s.db.ExecContext(ctx, query, args...)
	if err != nil {
		return 0, fmt.Errorf("tasks: delete runs: %w", err)
	}
	n, _ := res.RowsAffected()
	return int(n), s.deleteOrphanLogs(ctx)
}

func (s *RunStore) deleteOrphanLogs(ctx context.Context) error {
	if _, err := s.db.ExecContext(ctx, `DELETE FROM log_lines WHERE run_id NOT IN (SELECT id FROM runs)`); err != nil {
		return fmt.Errorf("tasks: delete orphan logs: %w", err)
	}
	return nil
}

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
	for query, dst := range map[string]*int64{"page_count": &pages, "freelist_count": &free, "page_size": &size} {
		if err := s.db.QueryRowContext(ctx, "PRAGMA "+query).Scan(dst); err != nil {
			return 0, fmt.Errorf("tasks: measure tasks.db: %w", err)
		}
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
		withLogs := true
		ids, err := s.oldestFinished(ctx, 1, withLogs)
		if err == nil && len(ids) == 0 {
			withLogs = false
			ids, err = s.oldestFinished(ctx, 50, withLogs)
		}
		if err != nil || len(ids) == 0 {
			return removed, err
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
		res, err := s.db.ExecContext(ctx, `DELETE FROM `+table+` WHERE `+column+` IN (`+marks+`)`, args...) //nolint:gosec // table and column are constants
		if err != nil {
			return removed, fmt.Errorf("tasks: prune by size: %w", err)
		}
		if !withLogs {
			n, _ := res.RowsAffected()
			removed += int(n)
		}
	}
	return removed, nil
}

func (s *RunStore) oldestFinished(ctx context.Context, limit int, withLogs bool) ([]string, error) {
	query := `SELECT id FROM runs WHERE status NOT IN ('queued','running')`
	if withLogs {
		query += ` AND EXISTS (SELECT 1 FROM log_lines WHERE run_id=runs.id)`
	}
	rows, err := s.db.QueryContext(ctx, query+` ORDER BY seq LIMIT ?`, limit)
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
