package api

import (
	"context"
	"io"
	"log/slog"
	"testing"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func TestDropOrphanRefusesBeforeTouchingTheSource(t *testing.T) {
	reg, err := engine.NewRegistry()
	if err != nil {
		t.Fatal(err)
	}
	conns := connections.NewService(reg, connections.NewFileStore(t.TempDir()), secrets.NewMemory())
	mgr, err := tasks.NewManager(tasks.ManagerConfig{ConfigDir: t.TempDir(), StateDir: t.TempDir(), Logger: slog.New(slog.NewTextHandler(io.Discard, nil))})
	if err != nil {
		t.Fatal(err)
	}
	defer mgr.Shutdown(false, 0)
	job, err := mgr.Jobs.Create(&queravuev1.Job{Kind: queravuev1.JobKind_JOB_KIND_SYNC, Spec: &queravuev1.Job_Sync{Sync: &queravuev1.SyncSpec{SourceConnectionId: "src"}}}, "owner")
	if err != nil {
		t.Fatal(err)
	}
	svc := NewSyncService(conns, mgr, nil)
	invalid := queravuev1.CompareErrorKind_COMPARE_ERROR_KIND_INVALID
	for _, tc := range []struct {
		label string
		req   *queravuev1.DropOrphanRequest
	}{
		{"no source", &queravuev1.DropOrphanRequest{Name: "queravue_x", Confirmed: true}},
		{"no name", &queravuev1.DropOrphanRequest{SourceConnectionId: "src", Confirmed: true}},
		{"foreign name", &queravuev1.DropOrphanRequest{SourceConnectionId: "src", Name: "other_slot", Confirmed: true}},
		{"prefix only", &queravuev1.DropOrphanRequest{SourceConnectionId: "src", Name: "queravue_", Confirmed: true}},
		{"not normalized", &queravuev1.DropOrphanRequest{SourceConnectionId: "src", Name: "queravue_A;drop", Confirmed: true}},
		{"owned", &queravuev1.DropOrphanRequest{SourceConnectionId: "src", Name: logical.SlotName(job.GetId()), Confirmed: true}},
		{"unknown source", &queravuev1.DropOrphanRequest{SourceConnectionId: "missing", Name: "queravue_x", Confirmed: true}},
	} {
		resp, err := svc.DropOrphan(context.Background(), tc.req)
		if err != nil || resp.GetDropped() || resp.GetError().GetKind() != invalid {
			t.Errorf("%s: %v %v", tc.label, resp, err)
		}
	}
}
