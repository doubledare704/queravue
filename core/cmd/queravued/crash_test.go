package main

import (
	"context"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"testing"
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func TestKillingTheAgentMidRunLeavesAnInterruptedRun(t *testing.T) {
	if testing.Short() || runtime.GOOS == "windows" {
		t.Skip("builds and kills a real agent")
	}
	dir, err := os.MkdirTemp("", "qv")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(dir) })
	bin := filepath.Join(dir, "queravued")
	if out, err := exec.Command("go", "build", "-tags", "taskstest", "-o", bin, ".").CombinedOutput(); err != nil {
		t.Fatalf("build: %v\n%s", err, out)
	}
	state, config := filepath.Join(dir, "s"), filepath.Join(dir, "s", "cfg")
	createOnceJob(t, filepath.Join(config, "jobs"))

	start := func() *exec.Cmd {
		cmd := exec.Command(bin, "agent", "run", "--state-dir", state, "--config-dir", config, "--secrets", "memory")
		if err := cmd.Start(); err != nil {
			t.Fatal(err)
		}
		t.Cleanup(func() { _ = cmd.Process.Kill(); _ = cmd.Wait() })
		return cmd
	}
	first := start()
	store, err := tasks.OpenRunStore(filepath.Join(state, "tasks.db"), nil)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = store.Close() }()
	waitForRun(t, store, tasks.StatusRunning)
	if err := first.Process.Kill(); err != nil {
		t.Fatal(err)
	}
	_ = first.Wait()
	start()
	interrupted := waitForRun(t, store, tasks.StatusInterrupted)
	if interrupted.Reason == "" || interrupted.FinishedAt.IsZero() {
		t.Errorf("interrupted run = %+v", interrupted)
	}
	runs, _, _ := store.ListRuns(context.Background(), tasks.RunFilter{})
	if len(runs) != 1 {
		t.Errorf("runs after restart = %d, want 1: the fire is used and is not replayed", len(runs))
	}
}

func createOnceJob(t *testing.T, jobsDir string) {
	t.Helper()
	jobs, err := tasks.OpenJobs(jobsDir, tasks.SystemClock{}, tasks.NewEvents(), nil)
	if err != nil {
		t.Fatal(err)
	}
	_, err = jobs.Create(&queravuev1.Job{
		Name: "slow", Enabled: true, ConnectionId: "c", Kind: queravuev1.JobKind_JOB_KIND_SCRIPT,
		Spec: &queravuev1.Job_Script{Script: &queravuev1.ScriptSpec{Source: &queravuev1.ScriptSpec_InlineText{InlineText: "x"}}},
		Triggers: []*queravuev1.Trigger{{Id: "once", Enabled: true, Schedule: &queravuev1.Trigger_Once{
			Once: &queravuev1.OnceSchedule{At: timestamppb.New(time.Now().Add(1500 * time.Millisecond))}}}},
	}, "slowjob")
	if err != nil {
		t.Fatal(err)
	}
}

func waitForRun(t *testing.T, store *tasks.RunStore, status tasks.Status) tasks.Run {
	t.Helper()
	deadline := time.Now().Add(30 * time.Second)
	for time.Now().Before(deadline) {
		runs, _, err := store.ListRuns(context.Background(), tasks.RunFilter{Statuses: []tasks.Status{status}})
		if err == nil && len(runs) > 0 {
			return runs[0]
		}
		time.Sleep(50 * time.Millisecond)
	}
	t.Fatalf("no run reached %s", status)
	return tasks.Run{}
}
