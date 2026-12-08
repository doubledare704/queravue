package tasks

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"fmt"
	"slices"
	"strings"
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/explain"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

// Statement classes recorded in a confirmation pin and shown in dialogs.
const (
	ClassRead  = "read-only"
	ClassWrite = "write"
	ClassDDL   = "ddl"
	ClassMongo = "mongo-script"
)

// Assessment says what a job would do, for Validate and the confirmation
// dialogs (ADR 0031 §2).
type Assessment struct {
	Effects           []string
	Classes           []string
	ContentHash       string
	NeedsConfirmation bool
}

// Assessor is implemented by a runner whose jobs can write to a connection.
type Assessor interface {
	Assess(ctx context.Context, job *queravuev1.Job) (Assessment, error)
}

// Classification counts the statements of a SQL script by class.
type Classification struct {
	Read, Write, DDL int
}

// ClassifyScript splits text with the dialect's lexer and classifies each
// statement; anything not recognised as a read counts as a write.
func ClassifyScript(d sqlsplit.Dialect, text string) Classification {
	var c Classification
	for _, r := range sqlsplit.Split(d, text) {
		switch explain.ClassifySQL(d, r.Text(text)) {
		case explain.ClassRead:
			c.Read++
		case explain.ClassDDL:
			c.DDL++
		default:
			c.Write++
		}
	}
	return c
}

// Statements is the number of statements counted.
func (c Classification) Statements() int { return c.Read + c.Write + c.DDL }

// CanWrite reports whether any statement changes data or schema.
func (c Classification) CanWrite() bool { return c.Write+c.DDL > 0 }

// Classes lists the classes present, in a fixed order.
func (c Classification) Classes() []string {
	var out []string
	if c.Read > 0 {
		out = append(out, ClassRead)
	}
	if c.Write > 0 {
		out = append(out, ClassWrite)
	}
	if c.DDL > 0 {
		out = append(out, ClassDDL)
	}
	return out
}

// Effects describes the counts in words.
func (c Classification) Effects() []string {
	out := []string{fmt.Sprintf("%d statements", c.Statements())}
	for _, part := range []struct {
		n     int
		label string
	}{{c.Read, "read-only"}, {c.Write, "write"}, {c.DDL, "schema (DDL)"}} {
		if part.n > 0 {
			out = append(out, fmt.Sprintf("%d %s", part.n, part.label))
		}
	}
	return out
}

// HashText is the hex SHA-256 pinned for a script.
func HashText(text string) string {
	sum := sha256.Sum256([]byte(text))
	return hex.EncodeToString(sum[:])
}

// NewPin records a confirmation of the assessed job.
func NewPin(a Assessment, now time.Time) *queravuev1.ConfirmationPin {
	return &queravuev1.ConfirmationPin{ContentHash: a.ContentHash, ConfirmedAt: timestamppb.New(now), Classes: slices.Clone(a.Classes)}
}

// ConfirmationMessage lists what the job will do, for the confirmation dialog.
func ConfirmationMessage(a Assessment) string {
	return "this job can write to a production connection: " + strings.Join(a.Effects, ", ")
}

// AssessJob asks the job's runner what the job would do. ok is false when
// the kind cannot write, so no confirmation applies.
func AssessJob(ctx context.Context, registry Registry, job *queravuev1.Job) (a Assessment, ok bool, err error) {
	runner, found := registry.Runner(KindOf(job.GetKind()))
	if !found {
		return Assessment{}, false, nil
	}
	assessor, isAssessor := runner.(Assessor)
	if !isAssessor {
		return Assessment{}, false, nil
	}
	a, err = assessor.Assess(ctx, job)
	return a, err == nil, err
}

// GateJob applies the save-time and enable-time confirmation. It returns an
// in-band error until confirmed, and then sets job.Pin to the new pin; a job
// that needs no confirmation loses any old pin. Callers pass a copy.
func GateJob(ctx context.Context, registry Registry, job *queravuev1.Job, confirmed bool, now time.Time) *queravuev1.TaskError {
	job.Pin = nil
	a, ok, err := AssessJob(ctx, registry, job)
	if err != nil {
		return RunnerTaskError(err)
	}
	if !ok || !a.NeedsConfirmation {
		return nil
	}
	if !confirmed {
		if job.GetSync() != nil {
			return NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_CONFIRMATION_REQUIRED,
				"this job will "+strings.Join(a.Effects, " and "), "Review the preflight and confirm the sync settings.")
		}
		return NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_CONFIRMATION_REQUIRED, ConfirmationMessage(a),
			"Confirm to save the job; it will be pinned to this script.")
	}
	job.Pin = NewPin(a, now)
	return nil
}

// PinProblem is the run-time re-check of a pin against the script's current
// hash. It returns nil when the pin is present and matches.
func PinProblem(pin *queravuev1.ConfirmationPin, currentHash string) *RunError {
	switch {
	case pin == nil || pin.GetContentHash() == "":
		return &RunError{Kind: ErrorConfirmationRequired, Message: "this job can write to a production connection and was never confirmed; save or enable it again to confirm"}
	case pin.GetContentHash() != currentHash:
		return &RunError{Kind: ErrorScriptChanged, Message: "the script changed after it was confirmed; save the job again to confirm the new script"}
	}
	return nil
}
