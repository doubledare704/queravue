// Package changesource defines how a continuous sync reads changes from a
// source engine (ADR 0036 §11). Checkpoints are opaque to everything but the
// source that issued them.
package changesource

import (
	"context"
	"errors"
	"time"
)

// Sentinel errors the runner maps to NEEDS_ATTENTION states.
var (
	ErrRecopyRequired = errors.New("changesource: checkpoint unusable, re-copy required")
	ErrSchemaDrift    = errors.New("changesource: source relation no longer matches the mapping")
)

// Checkpoint is an opaque resume position.
type Checkpoint string

// Op is the kind of a change.
type Op int

// Change operations.
const (
	OpInsert Op = iota + 1
	OpUpdate
	OpDelete
	OpTruncate
)

// Table names a source table.
type Table struct {
	Schema string
	Name   string
}

// Change is one row-level change; values stay in memory only.
type Change struct {
	Op    Op
	Table Table
	// Key holds the old key columns for deletes and key-changing updates, else the new key.
	Key map[string]any
	// Row holds the new row; columns in UnchangedColumns are absent from it.
	Row              map[string]any
	UnchangedColumns []string
}

// Transaction is one source transaction in commit order; End is safe to store after the target commits it.
type Transaction struct {
	Changes    []Change
	End        Checkpoint
	CommitTime time.Time
	Bytes      int
}

// Spec is what a source needs to know about a job.
type Spec struct {
	// Handle is the source-specific slot or stream name; empty before Snapshot.
	Handle string
	Tables []Table
}

// Check is one preflight result.
type Check struct {
	Name    string
	Failed  bool
	Warning bool
	Message string
	Fix     string
}

// Report is the result of Preflight.
type Report struct {
	Checks     []Check
	Orphans    []string
	WillCreate []string
}

// Snapshot is the consistent starting point: copy under ReadHandle, then stream from Start.
type Snapshot struct {
	Handle     string
	ReadHandle string
	Start      Checkpoint
}

// Source reads changes from one engine.
type Source interface {
	Preflight(ctx context.Context, spec Spec) (Report, error)
	Snapshot(ctx context.Context, spec Spec) (Snapshot, error)
	// Stream blocks, calling emit per committed source transaction; emit returning an error stops it.
	Stream(ctx context.Context, spec Spec, from Checkpoint, emit func(Transaction) error) error
	Acknowledge(ctx context.Context, spec Spec, upTo Checkpoint) error
	// RetainedBytes reports what the source keeps for this job, 0 when the engine keeps none.
	RetainedBytes(ctx context.Context, spec Spec) (uint64, error)
	// Drop removes the slot or stream state created by Snapshot.
	Drop(ctx context.Context, spec Spec) error
	Close(ctx context.Context) error
}
