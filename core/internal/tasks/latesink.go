package tasks

import (
	"context"
	"sync/atomic"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// LateSink is a RunSink whose target is bound after the scheduler exists.
type LateSink struct{ target atomic.Pointer[RunSink] }

// Bind sets the sink that receives emitted notifications.
func (l *LateSink) Bind(sink RunSink) { l.target.Store(&sink) }

// Emit implements RunSink; it drops notifications until Bind is called.
func (l *LateSink) Emit(ctx context.Context, job *queravuev1.Job, n Notification) {
	if t := l.target.Load(); t != nil {
		(*t).Emit(ctx, job, n)
	}
}
