package tasks

import (
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func timestampOrNil(t time.Time) *timestamppb.Timestamp {
	if t.IsZero() {
		return nil
	}
	return timestamppb.New(t)
}

// RunProto converts a stored run to the contract message.
func RunProto(r Run) *queravuev1.Run {
	out := &queravuev1.Run{
		Id: r.ID, JobId: r.JobID, JobName: r.JobName,
		Kind: ProtoKind(r.Kind), Status: ProtoStatus(r.Status),
		Attempt:     uint32(max(r.Attempt, 0)), //nolint:gosec // attempts are small
		TriggerKind: r.Trigger,
		ScheduledAt: timestampOrNil(r.ScheduledAt), StartedAt: timestampOrNil(r.StartedAt), FinishedAt: timestampOrNil(r.FinishedAt),
		Summary: &queravuev1.RunSummary{
			Rows: r.Summary.Rows, Bytes: r.Summary.Bytes, Statements: r.Summary.Statements, OutputPath: r.Summary.OutputPath,
			RowsSkipped: r.Summary.RowsSkipped,
		},
		Reason: r.Reason,
	}
	if r.ErrorKind != "" {
		out.Error = NewTaskError(ProtoErrorKind(r.ErrorKind), r.ErrorMessage, "")
	}
	return out
}
