package api

import (
	"context"
	"errors"
	"strings"
	"testing"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
)

func TestHistoryServiceErrorCodes(t *testing.T) {
	store, err := history.NewStore(":memory:", 10, nil)
	if err != nil {
		t.Fatal(err)
	}
	svc := NewHistoryService(store)

	canceledCtx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := svc.ListHistory(canceledCtx, &queravuev1.ListHistoryRequest{}); status.Code(err) != codes.Canceled {
		t.Errorf("ListHistory(canceled) = %v, want Canceled", status.Code(err))
	}
	if _, err := svc.ClearHistory(canceledCtx, &queravuev1.ClearHistoryRequest{}); status.Code(err) != codes.Canceled {
		t.Errorf("ClearHistory(canceled) = %v, want Canceled", status.Code(err))
	}

	expiredCtx, expireCancel := context.WithDeadline(context.Background(), time.Now().Add(-time.Second))
	defer expireCancel()
	if _, err := svc.ListHistory(expiredCtx, &queravuev1.ListHistoryRequest{}); status.Code(err) != codes.DeadlineExceeded {
		t.Errorf("ListHistory(expired) = %v, want DeadlineExceeded", status.Code(err))
	}
	if _, err := svc.ClearHistory(expiredCtx, &queravuev1.ClearHistoryRequest{}); status.Code(err) != codes.DeadlineExceeded {
		t.Errorf("ClearHistory(expired) = %v, want DeadlineExceeded", status.Code(err))
	}

	_ = store.Close()
	if _, err := svc.ListHistory(context.Background(), &queravuev1.ListHistoryRequest{}); status.Code(err) != codes.Internal {
		t.Errorf("ListHistory(closed) = %v, want Internal", status.Code(err))
	}
	if _, err := svc.ClearHistory(context.Background(), &queravuev1.ClearHistoryRequest{}); status.Code(err) != codes.Internal {
		t.Errorf("ClearHistory(closed) = %v, want Internal", status.Code(err))
	}
}

func TestHistoryErrorTextRedactsSecrets(t *testing.T) {
	raw := errors.New("dial postgres://admin:s3cr3t@db.local/app password=hunter2")
	got := historyErrorText(raw)
	if strings.Contains(got, "s3cr3t") || strings.Contains(got, "hunter2") {
		t.Fatalf("raw secret leaked into history error: %q", got)
	}

	ee := &engine.Error{Kind: engine.KindSQL, Msg: "syntax error near SELECT"}
	if got := historyErrorText(ee); got != "syntax error near SELECT" {
		t.Fatalf("engine error = %q, want %q", got, "syntax error near SELECT")
	}
}
