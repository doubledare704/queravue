package tasks

import queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"

var kindToProto = map[Kind]queravuev1.JobKind{
	KindScript:  queravuev1.JobKind_JOB_KIND_SCRIPT,
	KindExport:  queravuev1.JobKind_JOB_KIND_EXPORT,
	KindImport:  queravuev1.JobKind_JOB_KIND_IMPORT,
	KindCompare: queravuev1.JobKind_JOB_KIND_COMPARE,
	KindSync:    queravuev1.JobKind_JOB_KIND_SYNC,
}

// KindOf maps the contract enum to a registry kind; "" when unset.
func KindOf(k queravuev1.JobKind) Kind {
	for kind, proto := range kindToProto {
		if proto == k {
			return kind
		}
	}
	return ""
}

// ProtoKind maps a registry kind to the contract enum.
func ProtoKind(k Kind) queravuev1.JobKind { return kindToProto[k] }

var statusToProto = map[Status]queravuev1.RunStatus{
	StatusNeedsAttention: queravuev1.RunStatus_RUN_STATUS_NEEDS_ATTENTION,
	StatusQueued:         queravuev1.RunStatus_RUN_STATUS_QUEUED,
	StatusRunning:        queravuev1.RunStatus_RUN_STATUS_RUNNING,
	StatusSucceeded:      queravuev1.RunStatus_RUN_STATUS_SUCCEEDED,
	StatusFailed:         queravuev1.RunStatus_RUN_STATUS_FAILED,
	StatusCanceled:       queravuev1.RunStatus_RUN_STATUS_CANCELED,
	StatusTimedOut:       queravuev1.RunStatus_RUN_STATUS_TIMED_OUT,
	StatusSkipped:        queravuev1.RunStatus_RUN_STATUS_SKIPPED,
	StatusMissed:         queravuev1.RunStatus_RUN_STATUS_MISSED,
	StatusInterrupted:    queravuev1.RunStatus_RUN_STATUS_INTERRUPTED,
	StatusAbandoned:      queravuev1.RunStatus_RUN_STATUS_ABANDONED,
}

// ProtoStatus maps a run status to the contract enum.
func ProtoStatus(s Status) queravuev1.RunStatus { return statusToProto[s] }

// StatusOf maps the contract enum to a run status; "" when unset.
func StatusOf(s queravuev1.RunStatus) Status {
	for status, proto := range statusToProto {
		if proto == s {
			return status
		}
	}
	return ""
}

// Active reports whether a run in this status has not finished.
func (s Status) Active() bool { return s == StatusQueued || s == StatusRunning }

var errorKindToProto = map[ErrorKind]queravuev1.TaskErrorKind{
	ErrorNetwork:              queravuev1.TaskErrorKind_TASK_ERROR_KIND_NETWORK,
	ErrorTunnelLost:           queravuev1.TaskErrorKind_TASK_ERROR_KIND_TUNNEL_LOST,
	ErrorTimeout:              queravuev1.TaskErrorKind_TASK_ERROR_KIND_TIMEOUT,
	ErrorSecretsLocked:        queravuev1.TaskErrorKind_TASK_ERROR_KIND_SECRETS_LOCKED,
	ErrorServer:               queravuev1.TaskErrorKind_TASK_ERROR_KIND_SERVER,
	ErrorAuth:                 queravuev1.TaskErrorKind_TASK_ERROR_KIND_AUTH,
	ErrorConfirmationRequired: queravuev1.TaskErrorKind_TASK_ERROR_KIND_CONFIRMATION_REQUIRED,
	ErrorScriptChanged:        queravuev1.TaskErrorKind_TASK_ERROR_KIND_SCRIPT_CHANGED,
	ErrorWriteNotAllowed:      queravuev1.TaskErrorKind_TASK_ERROR_KIND_WRITE_NOT_ALLOWED,
	ErrorParse:                queravuev1.TaskErrorKind_TASK_ERROR_KIND_PARSE,
	ErrorMapping:              queravuev1.TaskErrorKind_TASK_ERROR_KIND_MAPPING,
	ErrorConstraint:           queravuev1.TaskErrorKind_TASK_ERROR_KIND_CONSTRAINT,
	ErrorUnsupported:          queravuev1.TaskErrorKind_TASK_ERROR_KIND_UNSUPPORTED,
	ErrorUnsupportedKind:      queravuev1.TaskErrorKind_TASK_ERROR_KIND_UNSUPPORTED_KIND,
	ErrorCanceled:             queravuev1.TaskErrorKind_TASK_ERROR_KIND_CANCELED,
	ErrorInternal:             queravuev1.TaskErrorKind_TASK_ERROR_KIND_INTERNAL,
	ErrorPathEscapesRoot:      queravuev1.TaskErrorKind_TASK_ERROR_KIND_PATH_ESCAPES_ROOT,
	ErrorFileMissing:          queravuev1.TaskErrorKind_TASK_ERROR_KIND_FILE_MISSING,
}

// ProtoErrorKind maps a run error kind to the contract enum.
func ProtoErrorKind(k ErrorKind) queravuev1.TaskErrorKind { return errorKindToProto[k] }

// ErrorKindOf maps the contract enum back; "" when unset.
func ErrorKindOf(k queravuev1.TaskErrorKind) ErrorKind {
	for kind, proto := range errorKindToProto {
		if proto == k {
			return kind
		}
	}
	return ""
}
