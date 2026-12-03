package api

import (
	"context"
	"io"
	"log/slog"
	"testing"
	"time"

	"google.golang.org/grpc"
	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"
	"google.golang.org/protobuf/types/known/timestamppb"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

var taskEpoch = time.Date(2026, 3, 10, 10, 0, 0, 0, time.UTC)

type taskFixture struct {
	svc    *TaskService
	mgr    *tasks.Manager
	clock  *taskstest.FakeClock
	runner *taskstest.FakeRunner
}

func newTaskFixture(t *testing.T) *taskFixture {
	t.Helper()
	clock := taskstest.NewFakeClock(taskEpoch)
	runner := &taskstest.FakeRunner{KindValue: tasks.KindScript}
	mgr, err := tasks.NewManager(tasks.ManagerConfig{
		ConfigDir: t.TempDir(), StateDir: t.TempDir(), Clock: clock, Runners: []tasks.Runner{runner},
		Logger: slog.New(slog.NewTextHandler(io.Discard, nil)),
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { mgr.Shutdown(false, 0) })
	return &taskFixture{svc: NewTaskService(mgr, false), mgr: mgr, clock: clock, runner: runner}
}

func scriptJob(name string) *queravuev1.Job {
	return &queravuev1.Job{
		Name: name, Enabled: true, ConnectionId: "conn", Kind: queravuev1.JobKind_JOB_KIND_SCRIPT,
		Spec: &queravuev1.Job_Script{Script: &queravuev1.ScriptSpec{Source: &queravuev1.ScriptSpec_InlineText{InlineText: "x"}}},
		Triggers: []*queravuev1.Trigger{{Enabled: true, Schedule: &queravuev1.Trigger_Cron{Cron: &queravuev1.CronSchedule{
			Expression: "0 3 * * *", TimeZone: "Europe/Kyiv"}}}},
	}
}

func (f *taskFixture) create(t *testing.T, name string) *queravuev1.Job {
	t.Helper()
	resp, err := f.svc.CreateJob(context.Background(), &queravuev1.CreateJobRequest{Job: scriptJob(name)})
	if err != nil || resp.GetError() != nil {
		t.Fatalf("create: %v %v", err, resp.GetError())
	}
	return resp.GetJob()
}

func TestCreateJobAssignsIdVersionAndTriggerIds(t *testing.T) {
	f := newTaskFixture(t)
	job := f.create(t, "nightly")
	if job.GetId() == "" || job.GetVersion() != 1 || job.GetTriggers()[0].GetId() == "" || job.GetCreatedAt() == nil {
		t.Fatalf("job = %v", job)
	}
	list, _ := f.svc.ListJobs(context.Background(), &queravuev1.ListJobsRequest{})
	if len(list.GetJobs()) != 1 {
		t.Fatalf("jobs = %d", len(list.GetJobs()))
	}
}

func TestCreateJobReportsInvalidInBand(t *testing.T) {
	f := newTaskFixture(t)
	cases := map[string]func(*queravuev1.Job){
		"no name":          func(j *queravuev1.Job) { j.Name = "" },
		"bad cron":         func(j *queravuev1.Job) { j.GetTriggers()[0].GetCron().Expression = "61 * * * *" },
		"unknown zone":     func(j *queravuev1.Job) { j.GetTriggers()[0].GetCron().TimeZone = "Mars/Base" },
		"short interval":   func(j *queravuev1.Job) { j.Triggers = []*queravuev1.Trigger{intervalTrigger(30)} },
		"timeout too low":  func(j *queravuev1.Job) { j.Policy = &queravuev1.JobPolicy{TimeoutSeconds: 1} },
		"spec missing":     func(j *queravuev1.Job) { j.Spec = nil },
		"too many trigger": func(j *queravuev1.Job) { j.Triggers = append(j.Triggers, make([]*queravuev1.Trigger, 8)...) },
	}
	for name, mutate := range cases {
		t.Run(name, func(t *testing.T) {
			job := scriptJob("j")
			mutate(job)
			resp, err := f.svc.CreateJob(context.Background(), &queravuev1.CreateJobRequest{Job: job})
			if err != nil || resp.GetError().GetKind() != queravuev1.TaskErrorKind_TASK_ERROR_KIND_INVALID {
				t.Fatalf("resp = %v, err = %v", resp, err)
			}
		})
	}
}

func intervalTrigger(seconds uint32) *queravuev1.Trigger {
	return &queravuev1.Trigger{Enabled: true, Schedule: &queravuev1.Trigger_Interval{Interval: &queravuev1.IntervalSchedule{
		EverySeconds: seconds, Anchor: timestamppb.New(taskEpoch)}}}
}

func TestCreateJobForAnUnregisteredKindIsUnsupported(t *testing.T) {
	f := newTaskFixture(t)
	job := scriptJob("j")
	job.Kind = queravuev1.JobKind_JOB_KIND_EXPORT
	job.Spec = &queravuev1.Job_Export{Export: &queravuev1.ExportSpec{}}
	resp, _ := f.svc.CreateJob(context.Background(), &queravuev1.CreateJobRequest{Job: job})
	if resp.GetError().GetKind() != queravuev1.TaskErrorKind_TASK_ERROR_KIND_UNSUPPORTED {
		t.Fatalf("error = %v", resp.GetError())
	}
}

func TestValidateJobDelegatesToTheRunner(t *testing.T) {
	f := newTaskFixture(t)
	f.runner.ValidateErr = &tasks.RunError{Kind: tasks.ErrorWriteNotAllowed, Message: "writes are not allowed"}
	resp, err := f.svc.ValidateJob(context.Background(), &queravuev1.ValidateJobRequest{Job: scriptJob("j")})
	if err != nil || len(resp.GetErrors()) != 1 || resp.GetErrors()[0].GetKind() != queravuev1.TaskErrorKind_TASK_ERROR_KIND_WRITE_NOT_ALLOWED {
		t.Fatalf("resp = %v, err = %v", resp, err)
	}
	f.runner.ValidateErr = nil
	resp, _ = f.svc.ValidateJob(context.Background(), &queravuev1.ValidateJobRequest{Job: scriptJob("j")})
	if len(resp.GetErrors()) != 0 {
		t.Fatalf("errors = %v", resp.GetErrors())
	}
}

func TestUpdateJobUsesOptimisticVersions(t *testing.T) {
	f := newTaskFixture(t)
	job := f.create(t, "a")
	job.Name = "b"
	ok, err := f.svc.UpdateJob(context.Background(), &queravuev1.UpdateJobRequest{Job: job, ExpectedVersion: 1})
	if err != nil || ok.GetJob().GetVersion() != 2 || ok.GetJob().GetName() != "b" {
		t.Fatalf("update = %v, %v", ok, err)
	}
	stale, _ := f.svc.UpdateJob(context.Background(), &queravuev1.UpdateJobRequest{Job: job, ExpectedVersion: 1})
	if stale.GetError().GetKind() != queravuev1.TaskErrorKind_TASK_ERROR_KIND_CONFLICT {
		t.Fatalf("stale update = %v", stale)
	}
}

func TestUnknownIdsAreNotFound(t *testing.T) {
	f := newTaskFixture(t)
	ctx := context.Background()
	_, getJob := f.svc.GetJob(ctx, &queravuev1.GetJobRequest{JobId: "x"})
	_, update := f.svc.UpdateJob(ctx, &queravuev1.UpdateJobRequest{Job: &queravuev1.Job{Id: "x"}})
	_, del := f.svc.DeleteJob(ctx, &queravuev1.DeleteJobRequest{JobId: "x"})
	_, enable := f.svc.SetJobEnabled(ctx, &queravuev1.SetJobEnabledRequest{JobId: "x"})
	_, runNow := f.svc.RunJobNow(ctx, &queravuev1.RunJobNowRequest{JobId: "x"})
	_, cancel := f.svc.CancelRun(ctx, &queravuev1.CancelRunRequest{RunId: "x"})
	_, getRun := f.svc.GetRun(ctx, &queravuev1.GetRunRequest{RunId: "x"})
	logs := f.svc.StreamRunLogs(&queravuev1.StreamRunLogsRequest{RunId: "x"}, &fakeLogStream{ctx: ctx})
	for name, err := range map[string]error{"GetJob": getJob, "UpdateJob": update, "DeleteJob": del, "SetJobEnabled": enable,
		"RunJobNow": runNow, "CancelRun": cancel, "GetRun": getRun, "StreamRunLogs": logs} {
		if status.Code(err) != codes.NotFound {
			t.Errorf("%s: code = %v, want NotFound", name, status.Code(err))
		}
	}
}

func TestSetJobEnabledAndDelete(t *testing.T) {
	f := newTaskFixture(t)
	ctx := context.Background()
	job := f.create(t, "a")
	off, err := f.svc.SetJobEnabled(ctx, &queravuev1.SetJobEnabledRequest{JobId: job.GetId(), Enabled: false})
	if err != nil || off.GetJob().GetEnabled() || off.GetJob().GetVersion() != 2 {
		t.Fatalf("disable = %v, %v", off, err)
	}
	if _, err := f.svc.DeleteJob(ctx, &queravuev1.DeleteJobRequest{JobId: job.GetId()}); err != nil {
		t.Fatal(err)
	}
	if _, err := f.svc.GetJob(ctx, &queravuev1.GetJobRequest{JobId: job.GetId()}); status.Code(err) != codes.NotFound {
		t.Fatalf("job survived delete: %v", err)
	}
}

func TestPreviewScheduleShowsDSTOffsets(t *testing.T) {
	f := newTaskFixture(t)
	resp, err := f.svc.PreviewSchedule(context.Background(), &queravuev1.PreviewScheduleRequest{
		Triggers: []*queravuev1.Trigger{{Enabled: true, Schedule: &queravuev1.Trigger_Cron{Cron: &queravuev1.CronSchedule{
			Expression: "0 12 * * *", TimeZone: "America/New_York"}}}},
		Count: 3, From: timestamppb.New(time.Date(2026, 3, 7, 0, 0, 0, 0, time.UTC)),
	})
	if err != nil || len(resp.GetFires()) != 3 {
		t.Fatalf("resp = %v, err = %v", resp, err)
	}
	offsets := []int32{resp.GetFires()[0].GetUtcOffsetSeconds(), resp.GetFires()[2].GetUtcOffsetSeconds()}
	if offsets[0] != -5*3600 || offsets[1] != -4*3600 {
		t.Errorf("offsets = %v, want EST then EDT", offsets)
	}
	if resp.GetFires()[0].GetLocalText() == "" || resp.GetFires()[0].GetTriggerId() == "" {
		t.Errorf("fire = %v", resp.GetFires()[0])
	}
}

func TestPreviewScheduleReportsTheCronFieldPosition(t *testing.T) {
	f := newTaskFixture(t)
	resp, _ := f.svc.PreviewSchedule(context.Background(), &queravuev1.PreviewScheduleRequest{
		Triggers: []*queravuev1.Trigger{{Enabled: true, Schedule: &queravuev1.Trigger_Cron{Cron: &queravuev1.CronSchedule{
			Expression: "0 25 * * *", TimeZone: "UTC"}}}},
	})
	if resp.GetError() == nil || resp.GetErrorPosition() != 2 {
		t.Fatalf("resp = %v", resp)
	}
}

func TestRunNowListRunsGetRunAndPrune(t *testing.T) {
	f := newTaskFixture(t)
	ctx := context.Background()
	job := f.create(t, "a")
	now, err := f.svc.RunJobNow(ctx, &queravuev1.RunJobNowRequest{JobId: job.GetId()})
	if err != nil || now.GetRunId() == "" {
		t.Fatalf("run now = %v, %v", now, err)
	}
	waitFor(t, func() bool {
		run, err := f.svc.GetRun(ctx, &queravuev1.GetRunRequest{RunId: now.GetRunId()})
		return err == nil && run.GetRun().GetStatus() == queravuev1.RunStatus_RUN_STATUS_SUCCEEDED
	})
	list, _ := f.svc.ListRuns(ctx, &queravuev1.ListRunsRequest{JobId: job.GetId(), Statuses: []queravuev1.RunStatus{queravuev1.RunStatus_RUN_STATUS_SUCCEEDED}})
	if len(list.GetRuns()) != 1 || list.GetRuns()[0].GetTriggerKind() != queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_MANUAL {
		t.Fatalf("runs = %v", list.GetRuns())
	}
	none, _ := f.svc.ListRuns(ctx, &queravuev1.ListRunsRequest{Statuses: []queravuev1.RunStatus{queravuev1.RunStatus_RUN_STATUS_FAILED}})
	if len(none.GetRuns()) != 0 {
		t.Fatalf("failed runs = %v", none.GetRuns())
	}
	pruned, _ := f.svc.PruneRuns(ctx, &queravuev1.PruneRunsRequest{JobId: job.GetId()})
	if pruned.GetDeleted() != 1 {
		t.Fatalf("deleted = %d", pruned.GetDeleted())
	}
}

func TestListRunsRejectsABadPageToken(t *testing.T) {
	f := newTaskFixture(t)
	_, err := f.svc.ListRuns(context.Background(), &queravuev1.ListRunsRequest{PageToken: "zzz"})
	if status.Code(err) != codes.InvalidArgument {
		t.Fatalf("code = %v", status.Code(err))
	}
}

func TestCapabilitiesListRegisteredKindsAndLimits(t *testing.T) {
	f := newTaskFixture(t)
	resp, err := f.svc.GetTaskCapabilities(context.Background(), &queravuev1.GetTaskCapabilitiesRequest{})
	if err != nil || len(resp.GetJobKinds()) != 1 || resp.GetJobKinds()[0] != queravuev1.JobKind_JOB_KIND_SCRIPT {
		t.Fatalf("resp = %v, err = %v", resp, err)
	}
	if resp.GetLimits().GetMaxTriggers() != 8 || resp.GetLimits().GetMinIntervalSeconds() != 60 || resp.GetLimits().GetMaxLogBytes() != 512<<10 {
		t.Errorf("limits = %v", resp.GetLimits())
	}
}

func TestStreamRunLogsReplaysAFinishedRun(t *testing.T) {
	f := newTaskFixture(t)
	f.runner.Func = func(_ context.Context, _ tasks.Job, env *tasks.RunEnv) (tasks.RunResult, error) {
		env.Log.Log(tasks.LevelInfo, "exported 10 rows")
		return tasks.RunResult{}, nil
	}
	ctx := context.Background()
	job := f.create(t, "a")
	now, _ := f.svc.RunJobNow(ctx, &queravuev1.RunJobNowRequest{JobId: job.GetId()})
	waitFor(t, func() bool {
		run, _ := f.svc.GetRun(ctx, &queravuev1.GetRunRequest{RunId: now.GetRunId()})
		return run.GetRun().GetStatus() == queravuev1.RunStatus_RUN_STATUS_SUCCEEDED
	})
	stream := &fakeLogStream{ctx: ctx}
	if err := f.svc.StreamRunLogs(&queravuev1.StreamRunLogsRequest{RunId: now.GetRunId()}, stream); err != nil {
		t.Fatal(err)
	}
	var messages []string
	for _, e := range stream.sent {
		messages = append(messages, e.GetEntry().GetMessage())
	}
	if len(messages) < 2 || messages[1] != "exported 10 rows" {
		t.Fatalf("messages = %q", messages)
	}
}

func TestWatchTasksSendsASnapshotThenChanges(t *testing.T) {
	f := newTaskFixture(t)
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	f.create(t, "existing")
	stream := &fakeWatchStream{ctx: ctx, events: make(chan *queravuev1.WatchTasksResponse, 16)}
	done := make(chan error, 1)
	go func() { done <- f.svc.WatchTasks(&queravuev1.WatchTasksRequest{}, stream) }()
	first := <-stream.events
	if len(first.GetSnapshot().GetJobs()) != 1 {
		t.Fatalf("snapshot = %v", first)
	}
	f.create(t, "added")
	change := <-stream.events
	if change.GetChange().GetJobChanged().GetName() != "added" {
		t.Fatalf("change = %v", change)
	}
	cancel()
	if err := <-done; err != nil {
		t.Error(err)
	}
}

func waitFor(t *testing.T, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for !cond() {
		if time.Now().After(deadline) {
			t.Fatal("timed out")
		}
		time.Sleep(time.Millisecond)
	}
}

type fakeLogStream struct {
	grpc.ServerStream
	ctx  context.Context
	sent []*queravuev1.StreamRunLogsResponse
}

func (s *fakeLogStream) Context() context.Context { return s.ctx }
func (s *fakeLogStream) Send(r *queravuev1.StreamRunLogsResponse) error {
	s.sent = append(s.sent, r)
	return nil
}

type fakeWatchStream struct {
	grpc.ServerStream
	ctx    context.Context
	events chan *queravuev1.WatchTasksResponse
}

func (s *fakeWatchStream) Context() context.Context { return s.ctx }
func (s *fakeWatchStream) Send(r *queravuev1.WatchTasksResponse) error {
	s.events <- r
	return nil
}
