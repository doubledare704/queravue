package tasks

import (
	"context"
	"errors"
	"fmt"
	"slices"
	"strings"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func durationSeconds(s uint32) time.Duration { return time.Duration(s) * time.Second }

// NewTaskError builds the in-band error of ADR 0033 §6.
func NewTaskError(kind queravuev1.TaskErrorKind, message, hint string) *queravuev1.TaskError {
	return &queravuev1.TaskError{Kind: kind, Message: message, Hint: hint}
}

func invalid(format string, args ...any) *queravuev1.TaskError {
	return NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_INVALID, fmt.Sprintf(format, args...), "")
}

// ValidateDefinition checks a job without executing it. A kind that is not
// registered is UNSUPPORTED; the kind's own checks come from its runner.
func ValidateDefinition(ctx context.Context, job *queravuev1.Job, registry Registry) []*queravuev1.TaskError {
	var errs []*queravuev1.TaskError
	if strings.TrimSpace(job.GetName()) == "" {
		errs = append(errs, invalid("a job needs a name"))
	}
	if len(job.GetName()) > 200 {
		errs = append(errs, invalid("a job name is at most 200 characters"))
	}
	if job.GetConnectionId() == "" && job.GetSync() == nil && job.GetCompare() == nil {
		errs = append(errs, invalid("a job needs a connection"))
	}
	errs = append(errs, validateSpecShape(job)...)
	errs = append(errs, validateCompareNotify(job)...)
	errs = append(errs, validatePolicy(job.GetPolicy())...)
	if _, err := BuildTriggers(job.GetTriggers()); err != nil {
		errs = append(errs, invalid("%s", err.Error()))
	}
	return append(errs, validateWithRunner(ctx, job, registry)...)
}

func validateSpecShape(job *queravuev1.Job) []*queravuev1.TaskError {
	kind := KindOf(job.GetKind())
	if kind == "" {
		return []*queravuev1.TaskError{invalid("a job needs a kind")}
	}
	matches := map[Kind]bool{
		KindScript:  job.GetScript() != nil,
		KindExport:  job.GetExport() != nil,
		KindImport:  job.GetImport() != nil,
		KindCompare: job.GetCompare() != nil,
		KindSync:    job.GetSync() != nil,
	}
	if present, known := matches[kind]; known && !present {
		return []*queravuev1.TaskError{invalid("a %s job needs its %s settings", kind, kind)}
	}
	return nil
}

func validateCompareNotify(job *queravuev1.Job) []*queravuev1.TaskError {
	spec := job.GetCompare()
	if spec == nil || !spec.GetNotifyOnDrift() {
		return nil
	}
	for _, rule := range job.GetNotify() {
		if rule.GetChannelId() != "" && slices.Contains(rule.GetEvents(), queravuev1.NotifyEvent_NOTIFY_EVENT_SUCCESS) {
			return nil
		}
	}
	return []*queravuev1.TaskError{invalid("notify_on_drift requires at least one notification rule with the SUCCESS event")}
}

func validatePolicy(p *queravuev1.JobPolicy) []*queravuev1.TaskError {
	var errs []*queravuev1.TaskError
	if t := durationSeconds(p.GetTimeoutSeconds()); t != 0 && (t < MinTimeout || t > MaxTimeout) {
		errs = append(errs, invalid("the timeout must be between %s and %s", MinTimeout, MaxTimeout))
	}
	if p.GetRetry().GetMaxAttempts() > 10 {
		errs = append(errs, invalid("a job retries at most 10 attempts"))
	}
	if f := p.GetRetry().GetFactor(); f != 0 && (f < 1 || f > 10) {
		errs = append(errs, invalid("the backoff factor must be between 1 and 10"))
	}
	return errs
}

func validateWithRunner(ctx context.Context, job *queravuev1.Job, registry Registry) []*queravuev1.TaskError {
	kind := KindOf(job.GetKind())
	if kind == "" {
		return nil
	}
	runner, ok := registry.Runner(kind)
	if !ok {
		return []*queravuev1.TaskError{NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_UNSUPPORTED,
			fmt.Sprintf("this Queravue cannot run %s jobs", kind), "")}
	}
	if err := runner.Validate(ctx, RunnerJob(job)); err != nil {
		return []*queravuev1.TaskError{RunnerTaskError(err)}
	}
	return nil
}

// RunnerTaskError converts a runner failure to the in-band contract error.
func RunnerTaskError(err error) *queravuev1.TaskError {
	var runErr *RunError
	if errors.As(err, &runErr) {
		kind := ProtoErrorKind(runErr.Kind)
		if kind == queravuev1.TaskErrorKind_TASK_ERROR_KIND_UNSPECIFIED {
			kind = queravuev1.TaskErrorKind_TASK_ERROR_KIND_INVALID
		}
		return NewTaskError(kind, runErr.Message, "")
	}
	return NewTaskError(queravuev1.TaskErrorKind_TASK_ERROR_KIND_INVALID, "the job did not validate", "")
}

// RunnerJob converts a stored job to the value runners receive.
func RunnerJob(job *queravuev1.Job) Job {
	policy := PolicyOf(job.GetPolicy())
	out := Job{
		ID: job.GetId(), Name: job.GetName(), Kind: KindOf(job.GetKind()),
		ConnectionID: job.GetConnectionId(), Pin: job.GetPin(),
		Policy:   Policy{Timeout: policy.Timeout, MaxAttempts: policy.MaxAttempts},
		TimeZone: jobTimeZone(job),
	}
	switch spec := job.GetSpec().(type) {
	case *queravuev1.Job_Compare:
		out.Spec = spec.Compare
	case *queravuev1.Job_Sync:
		out.Spec = spec.Sync
	case *queravuev1.Job_Script:
		out.Spec = spec.Script
	case *queravuev1.Job_Export:
		out.Spec = spec.Export
	case *queravuev1.Job_Import:
		out.Spec = spec.Import
	}
	return out
}

func jobTimeZone(job *queravuev1.Job) string {
	for _, t := range job.GetTriggers() {
		if zone := t.GetCron().GetTimeZone(); zone != "" {
			return zone
		}
	}
	return ""
}
