// Package tasks holds the types and interfaces of the job scheduler
// (ADR 0030). Behaviour arrives in later iteration 15 PRs.
package tasks

import (
	"context"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Kind names a job kind in the registry.
type Kind string

// Job kinds.
const (
	KindScript  Kind = "script"
	KindExport  Kind = "export"
	KindImport  Kind = "import"
	KindCompare Kind = "compare"
	KindSync    Kind = "sync"
)

// Status is the state of a run.
type Status string

// Run states.
const (
	StatusQueued         Status = "queued"
	StatusRunning        Status = "running"
	StatusSucceeded      Status = "succeeded"
	StatusFailed         Status = "failed"
	StatusCanceled       Status = "canceled"
	StatusTimedOut       Status = "timed_out"
	StatusSkipped        Status = "skipped"
	StatusMissed         Status = "missed"
	StatusInterrupted    Status = "interrupted"
	StatusAbandoned      Status = "abandoned"
	StatusNeedsAttention Status = "needs_attention"
)

// ErrorKind classifies a run failure.
type ErrorKind string

// Run error kinds that decide retry behaviour (ADR 0030 §10).
const (
	ErrorNetwork              ErrorKind = "network"
	ErrorTunnelLost           ErrorKind = "tunnel_lost"
	ErrorTimeout              ErrorKind = "timeout"
	ErrorSecretsLocked        ErrorKind = "secrets_locked"
	ErrorServer               ErrorKind = "server"
	ErrorAuth                 ErrorKind = "auth"
	ErrorConfirmationRequired ErrorKind = "confirmation_required"
	ErrorScriptChanged        ErrorKind = "script_changed"
	ErrorWriteNotAllowed      ErrorKind = "write_not_allowed"
	ErrorParse                ErrorKind = "parse"
	ErrorMapping              ErrorKind = "mapping"
	ErrorConstraint           ErrorKind = "constraint"
	ErrorUnsupported          ErrorKind = "unsupported"
	ErrorUnsupportedKind      ErrorKind = "unsupported_kind"
	ErrorCanceled             ErrorKind = "canceled"
	ErrorInternal             ErrorKind = "internal"
	ErrorPathEscapesRoot      ErrorKind = "path_escapes_root"
	ErrorFileMissing          ErrorKind = "file_missing"
)

// RunError is a typed run failure. Message never holds secrets or row data.
type RunError struct {
	Kind    ErrorKind
	Message string
}

func (e *RunError) Error() string { return string(e.Kind) + ": " + e.Message }

// AttentionError pauses a continuous job until the user intervenes.
type AttentionError struct {
	Reason  string
	Message string
}

func (e *AttentionError) Error() string { return e.Message }

// Job is the stored definition a runner receives. Spec is the kind's own
// type, decoded by the runner that registered for Kind.
type Job struct {
	ID           string
	Name         string
	Kind         Kind
	ConnectionID string
	Production   bool
	Spec         any
	TimeZone     string
	Policy       Policy
	Pin          *queravuev1.ConfirmationPin
}

// Policy is the execution policy of a job.
type Policy struct {
	Timeout     time.Duration
	MaxAttempts int
}

// RunSummary holds counts of a run. Never row data.
type RunSummary struct {
	Rows        uint64
	Bytes       uint64
	Statements  uint32
	OutputPath  string
	RowsSkipped uint64
}

// RunResult is what a runner returns on success.
type RunResult struct {
	Summary RunSummary
	// SkipReason, when set on a success, records the run as skipped with this reason.
	SkipReason     string
	SuppressNotify bool
	NotifyTitle    string
	NotifyDetail   string
}

// Level is the severity of a log line.
type Level int

// Log levels.
const (
	LevelInfo Level = iota + 1
	LevelWarn
	LevelError
)

// RunLog receives structured progress lines. Messages never hold row values,
// statement text or credentials (ADR 0033 §1).
type RunLog interface {
	Log(level Level, message string)
}

// RunEnv is what the scheduler gives a runner for one attempt.
type RunEnv struct {
	RunID   string
	Attempt int
	Log     RunLog
	Clock   Clock
	Outputs OutputHistory
}

// OutputHistory lists the output paths that earlier runs of a job recorded, newest first.
type OutputHistory interface {
	OutputPaths(ctx context.Context, jobID string) ([]string, error)
}

// Runner executes one kind of job.
type Runner interface {
	Kind() Kind
	Validate(ctx context.Context, job Job) error
	Run(ctx context.Context, job Job, env *RunEnv) (RunResult, error)
}

// Registry maps kinds to runners. Kinds are listed in registration order.
type Registry interface {
	Register(runner Runner) error
	Runner(kind Kind) (Runner, bool)
	Kinds() []Kind
}

// Event is an outcome a notification rule listens for.
type Event string

// Notification events.
const (
	EventFailure Event = "failure"
	EventSuccess Event = "success"
	EventMissed  Event = "missed"
)

// Notification is the data a channel may send. Paths are relative to their
// root; there is no row data (ADR 0032 §4).
type Notification struct {
	DeliveryID string
	Event      Event
	JobID      string
	JobName    string
	JobKind    Kind
	RunID      string
	Status     Status
	Attempt    int
	ErrorKind  ErrorKind
	// ErrorMessage is the runner's message, to be redacted before it leaves core.
	ErrorMessage string
	Trigger      queravuev1.RunTriggerKind
	ScheduledAt  time.Time
	StartedAt    time.Time
	FinishedAt   time.Time
	Duration     time.Duration
	Summary      RunSummary
	HeldBack     int
	Title        string `json:"title,omitempty"`
	Detail       string `json:"detail,omitempty"`
}

// Notifier delivers one notification to one channel.
type Notifier interface {
	Notify(ctx context.Context, n Notification) error
}

// Clock is the scheduler's source of time, replaceable in tests.
type Clock interface {
	Now() time.Time
	NewTimer(d time.Duration) Timer
}

// Timer is a stoppable one-shot timer.
type Timer interface {
	C() <-chan time.Time
	Stop() bool
}
