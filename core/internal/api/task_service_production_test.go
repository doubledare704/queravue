package api

import (
	"context"
	"io"
	"log/slog"
	"testing"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

type writingRunner struct {
	taskstest.FakeRunner
	hash string
}

func (r *writingRunner) Assess(context.Context, *queravuev1.Job) (tasks.Assessment, error) {
	return tasks.Assessment{Effects: []string{"2 statements", "1 write"}, Classes: []string{tasks.ClassWrite}, ContentHash: r.hash, NeedsConfirmation: true}, nil
}

func newProductionFixture(t *testing.T) (*TaskService, *tasks.Manager, *writingRunner) {
	t.Helper()
	runner := &writingRunner{FakeRunner: taskstest.FakeRunner{KindValue: tasks.KindScript}, hash: "h1"}
	mgr, err := tasks.NewManager(tasks.ManagerConfig{
		ConfigDir: t.TempDir(), StateDir: t.TempDir(), Clock: taskstest.NewFakeClock(taskEpoch), Runners: []tasks.Runner{runner},
		Logger: slog.New(slog.NewTextHandler(io.Discard, nil)),
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { mgr.Shutdown(false, 0) })
	return NewTaskService(mgr, false), mgr, runner
}

func needsTaskConfirmation(e *queravuev1.TaskError) bool {
	return e.GetKind() == queravuev1.TaskErrorKind_TASK_ERROR_KIND_CONFIRMATION_REQUIRED
}

func TestSavingAWritingProductionJobNeedsConfirmationAndStoresAPin(t *testing.T) {
	svc, _, _ := newProductionFixture(t)
	ctx := context.Background()
	resp, err := svc.CreateJob(ctx, &queravuev1.CreateJobRequest{Job: scriptJob("w")})
	if err != nil || !needsTaskConfirmation(resp.GetError()) || resp.GetJob() != nil {
		t.Fatalf("unconfirmed create = %v, %v", resp, err)
	}
	resp, err = svc.CreateJob(ctx, &queravuev1.CreateJobRequest{Job: scriptJob("w"), Confirmed: true})
	if err != nil || resp.GetError() != nil || resp.GetJob().GetPin().GetContentHash() != "h1" || resp.GetJob().GetPin().GetConfirmedAt() == nil {
		t.Fatalf("confirmed create = %v, %v", resp, err)
	}
}

func TestClientCannotForgeAPin(t *testing.T) {
	svc, _, _ := newProductionFixture(t)
	job := scriptJob("w")
	job.Pin = &queravuev1.ConfirmationPin{ContentHash: "h1"}
	resp, _ := svc.CreateJob(context.Background(), &queravuev1.CreateJobRequest{Job: job})
	if !needsTaskConfirmation(resp.GetError()) {
		t.Fatalf("a forged pin skipped the confirmation: %v", resp)
	}
}

func TestUpdateRepinsOnlyWhenConfirmed(t *testing.T) {
	svc, mgr, runner := newProductionFixture(t)
	ctx := context.Background()
	created, _ := svc.CreateJob(ctx, &queravuev1.CreateJobRequest{Job: scriptJob("w"), Confirmed: true})
	edit := created.GetJob()
	runner.hash = "h2"
	resp, _ := svc.UpdateJob(ctx, &queravuev1.UpdateJobRequest{Job: edit, ExpectedVersion: edit.GetVersion()})
	if !needsTaskConfirmation(resp.GetError()) {
		t.Fatalf("unconfirmed update = %v", resp)
	}
	if stored, _ := mgr.Jobs.Get(edit.GetId()); stored.GetPin().GetContentHash() != "h1" {
		t.Fatal("a refused update changed the pin")
	}
	resp, _ = svc.UpdateJob(ctx, &queravuev1.UpdateJobRequest{Job: edit, ExpectedVersion: edit.GetVersion(), Confirmed: true})
	if resp.GetError() != nil || resp.GetJob().GetPin().GetContentHash() != "h2" {
		t.Fatalf("confirmed update = %v", resp)
	}
}

func TestEnablingNeedsConfirmation(t *testing.T) {
	svc, mgr, _ := newProductionFixture(t)
	ctx := context.Background()
	created, _ := svc.CreateJob(ctx, &queravuev1.CreateJobRequest{Job: scriptJob("w"), Confirmed: true})
	id := created.GetJob().GetId()
	if _, err := svc.SetJobEnabled(ctx, &queravuev1.SetJobEnabledRequest{JobId: id, Enabled: false}); err != nil {
		t.Fatal(err)
	}
	resp, _ := svc.SetJobEnabled(ctx, &queravuev1.SetJobEnabledRequest{JobId: id, Enabled: true})
	if !needsTaskConfirmation(resp.GetError()) {
		t.Fatalf("unconfirmed enable = %v", resp)
	}
	if stored, _ := mgr.Jobs.Get(id); stored.GetEnabled() {
		t.Fatal("the job was enabled without confirmation")
	}
	resp, _ = svc.SetJobEnabled(ctx, &queravuev1.SetJobEnabledRequest{JobId: id, Enabled: true, Confirmed: true})
	if resp.GetError() != nil || !resp.GetJob().GetEnabled() || resp.GetJob().GetPin() == nil {
		t.Fatalf("confirmed enable = %v", resp)
	}
}

func TestRunNowAsksAgainAndStoresThePin(t *testing.T) {
	svc, mgr, _ := newProductionFixture(t)
	ctx := context.Background()
	created, _ := svc.CreateJob(ctx, &queravuev1.CreateJobRequest{Job: scriptJob("w"), Confirmed: true})
	id := created.GetJob().GetId()
	resp, _ := svc.RunJobNow(ctx, &queravuev1.RunJobNowRequest{JobId: id})
	if !needsTaskConfirmation(resp.GetError()) || resp.GetRunId() != "" {
		t.Fatalf("unconfirmed run now = %v", resp)
	}
	resp, _ = svc.RunJobNow(ctx, &queravuev1.RunJobNowRequest{JobId: id, Confirmed: true})
	if resp.GetError() != nil || resp.GetRunId() == "" {
		t.Fatalf("confirmed run now = %v", resp)
	}
	if stored, _ := mgr.Jobs.Get(id); stored.GetPin() == nil {
		t.Fatal("the confirmation was not pinned")
	}
}

func TestValidateReturnsTheClassification(t *testing.T) {
	svc, _, _ := newProductionFixture(t)
	resp, err := svc.ValidateJob(context.Background(), &queravuev1.ValidateJobRequest{Job: scriptJob("w")})
	if err != nil || len(resp.GetErrors()) != 0 || !resp.GetNeedsConfirmation() || len(resp.GetEffects()) != 2 {
		t.Fatalf("validate = %v, %v", resp, err)
	}
}
