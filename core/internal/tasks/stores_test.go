package tasks_test

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	_ "modernc.org/sqlite"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

func openMemoryStore(t *testing.T) *tasks.RunStore {
	t.Helper()
	store, err := tasks.OpenRunStore(":memory:", quietLogger())
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = store.Close() })
	return store
}

func insertFinished(t *testing.T, store *tasks.RunStore, jobID string, n int, finished time.Time) {
	t.Helper()
	run := tasks.Run{
		ID: fmt.Sprintf("%s-%d", jobID, n), JobID: jobID, JobName: jobID, Kind: tasks.KindScript,
		Status: tasks.StatusSucceeded, ScheduledAt: finished, FinishedAt: finished,
	}
	if _, err := store.InsertRun(context.Background(), run); err != nil {
		t.Fatal(err)
	}
}

func TestRunStoreRefusesANewerFormat(t *testing.T) {
	path := filepath.Join(t.TempDir(), "tasks.db")
	store, err := tasks.OpenRunStore(path, quietLogger())
	if err != nil {
		t.Fatal(err)
	}
	_ = store.Close()
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := db.Exec(`UPDATE meta SET value='99' WHERE key='format_version'`); err != nil {
		t.Fatal(err)
	}
	_ = db.Close()
	if _, err := tasks.OpenRunStore(path, quietLogger()); !errors.Is(err, tasks.ErrFormatTooNew) {
		t.Fatalf("err = %v, want ErrFormatTooNew", err)
	}
}

func TestRunStoreReopensAtTheCurrentFormat(t *testing.T) {
	path := filepath.Join(t.TempDir(), "tasks.db")
	for range 2 {
		store, err := tasks.OpenRunStore(path, quietLogger())
		if err != nil {
			t.Fatal(err)
		}
		_ = store.Close()
	}
}

func TestInsertRunIgnoresADuplicateFireKey(t *testing.T) {
	store := openMemoryStore(t)
	run := tasks.Run{ID: "a", JobID: "j", Kind: tasks.KindScript, Status: tasks.StatusQueued, ScheduledAt: epoch, FireKey: tasks.FireKey("j", "t", epoch)}
	first, _ := store.InsertRun(context.Background(), run)
	run.ID = "b"
	second, _ := store.InsertRun(context.Background(), run)
	if !first || second {
		t.Fatalf("inserted = %v, %v; want true, false", first, second)
	}
}

func TestRetentionByCount(t *testing.T) {
	store := openMemoryStore(t)
	for n := range 6 {
		insertFinished(t, store, "j", n, epoch.Add(time.Duration(n)*time.Minute))
	}
	removed, err := store.Prune(context.Background(), tasks.Retention{PerJob: 2}, epoch.Add(time.Hour))
	if err != nil {
		t.Fatal(err)
	}
	runs, _, _ := store.ListRuns(context.Background(), tasks.RunFilter{JobID: "j"})
	if removed != 4 || len(runs) != 2 || runs[0].ID != "j-5" {
		t.Fatalf("removed = %d, kept = %+v", removed, runs)
	}
}

func TestRetentionByAgeKeepsActiveRuns(t *testing.T) {
	store := openMemoryStore(t)
	insertFinished(t, store, "j", 1, epoch.Add(-100*24*time.Hour))
	insertFinished(t, store, "j", 2, epoch.Add(-time.Hour))
	_, _ = store.InsertRun(context.Background(), tasks.Run{ID: "active", JobID: "j", Kind: tasks.KindScript, Status: tasks.StatusRunning, ScheduledAt: epoch.Add(-200 * 24 * time.Hour)})
	if _, err := store.Prune(context.Background(), tasks.Retention{MaxAge: 90 * 24 * time.Hour}, epoch); err != nil {
		t.Fatal(err)
	}
	runs, _, _ := store.ListRuns(context.Background(), tasks.RunFilter{JobID: "j"})
	if len(runs) != 2 {
		t.Fatalf("kept %d runs, want 2", len(runs))
	}
}

func TestRetentionBySizeDropsLogsBeforeRuns(t *testing.T) {
	store := openMemoryStore(t)
	ctx := context.Background()
	payload := strings.Repeat("x", 1500)
	for n := range 20 {
		insertFinished(t, store, "j", n, epoch.Add(time.Duration(n)*time.Minute))
		lines := make([]tasks.LogLine, 40)
		for i := range lines {
			lines[i] = tasks.LogLine{Seq: uint64(i + 1), Time: epoch, Level: tasks.LevelInfo, Message: payload}
		}
		if err := store.AppendLines(ctx, fmt.Sprintf("j-%d", n), lines); err != nil {
			t.Fatal(err)
		}
	}
	removed, err := store.Prune(ctx, tasks.Retention{MaxBytes: 700 << 10}, epoch.Add(time.Hour))
	if err != nil {
		t.Fatal(err)
	}
	if removed != 0 {
		t.Errorf("removed %d runs; logs should have gone first", removed)
	}
	oldest, _ := store.Lines(ctx, "j-0", 1, 10)
	newest, _ := store.Lines(ctx, "j-19", 1, 10)
	if len(oldest) != 0 || len(newest) == 0 {
		t.Errorf("oldest has %d lines, newest has %d", len(oldest), len(newest))
	}
	if run, ok, _ := store.GetRun(ctx, "j-0"); !ok || run.Status != tasks.StatusSucceeded {
		t.Error("the summary row of the oldest run must outlive its log")
	}
}

func TestRetentionBySizeDropsOldestRunsWhenLogsAreGone(t *testing.T) {
	store := openMemoryStore(t)
	ctx := context.Background()
	for n := range 3000 {
		insertFinished(t, store, "j", n, epoch.Add(time.Duration(n)*time.Second))
	}
	removed, err := store.Prune(ctx, tasks.Retention{MaxBytes: 100 << 10}, epoch.Add(24*time.Hour))
	if err != nil || removed == 0 {
		t.Fatalf("removed = %d, err = %v", removed, err)
	}
}

func TestStoreKeepsSchedulerStateAndForgetsIt(t *testing.T) {
	store := openMemoryStore(t)
	ctx := context.Background()
	if _, seen, _ := store.State(ctx, "j"); seen {
		t.Fatal("unseen job reported as seen")
	}
	want := tasks.JobState{LastEvaluated: epoch.Truncate(time.Millisecond), AuthFailures: 2}
	_ = store.SaveState(ctx, "j", want)
	got, seen, _ := store.State(ctx, "j")
	if !seen || !got.LastEvaluated.Equal(want.LastEvaluated) || got.AuthFailures != 2 {
		t.Fatalf("state = %+v", got)
	}
	_ = store.DeleteState(ctx, "j")
	if _, seen, _ := store.State(ctx, "j"); seen {
		t.Fatal("state survived delete")
	}
}

func TestListRunsPaginatesNewestFirst(t *testing.T) {
	store := openMemoryStore(t)
	for n := range 5 {
		insertFinished(t, store, "j", n, epoch)
	}
	first, next, _ := store.ListRuns(context.Background(), tasks.RunFilter{Limit: 2})
	second, _, _ := store.ListRuns(context.Background(), tasks.RunFilter{Limit: 2, BeforeSeq: next})
	if len(first) != 2 || len(second) != 2 || first[0].ID != "j-4" || second[0].ID != "j-2" {
		t.Fatalf("pages = %v / %v", first, second)
	}
}

func openJobs(t *testing.T, dir string) *tasks.Jobs {
	t.Helper()
	jobs, err := tasks.OpenJobs(dir, taskstest.NewFakeClock(epoch), tasks.NewEvents(), quietLogger())
	if err != nil {
		t.Fatal(err)
	}
	return jobs
}

func sampleJob(name string) *queravuev1.Job {
	return &queravuev1.Job{Name: name, Enabled: true, ConnectionId: "c", Kind: queravuev1.JobKind_JOB_KIND_SCRIPT,
		Spec: &queravuev1.Job_Script{Script: &queravuev1.ScriptSpec{Source: &queravuev1.ScriptSpec_InlineText{InlineText: "x"}}}}
}

func TestJobFileIsReadableJSONWithAFormatVersion(t *testing.T) {
	dir := t.TempDir()
	jobs := openJobs(t, dir)
	if _, err := jobs.Create(sampleJob("nightly"), "j1"); err != nil {
		t.Fatal(err)
	}
	data, err := os.ReadFile(filepath.Join(dir, "j1.json"))
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(data), `"format_version": 1`) || !strings.Contains(string(data), "nightly") {
		t.Fatalf("job file:\n%s", data)
	}
	entries, _ := os.ReadDir(dir)
	if len(entries) != 1 {
		t.Fatalf("directory holds %d entries after an atomic write, want 1", len(entries))
	}
}

func TestOneCorruptJobFileIsReportedOnThatJobOnly(t *testing.T) {
	dir := t.TempDir()
	jobs := openJobs(t, dir)
	if _, err := jobs.Create(sampleJob("good"), "good"); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "bad.json"), []byte("{not json"), 0o600); err != nil {
		t.Fatal(err)
	}
	if err := jobs.Refresh(); err != nil {
		t.Fatal(err)
	}
	bad, _ := jobs.Get("bad")
	good, _ := jobs.Get("good")
	if bad.GetDefinitionError() == nil || good.GetDefinitionError() != nil {
		t.Fatalf("bad = %v, good = %v", bad.GetDefinitionError(), good.GetDefinitionError())
	}
	if len(jobs.List()) != 2 {
		t.Fatalf("jobs = %d", len(jobs.List()))
	}
}

func TestCorruptJobFileDoesNotStopTheScheduler(t *testing.T) {
	h := newHarness(t)
	good := h.intervalJob(time.Minute)
	if err := os.WriteFile(filepath.Join(h.configs, "jobs", "bad.json"), []byte("{not json"), 0o600); err != nil {
		t.Fatal(err)
	}
	h.tick()
	h.advanceAndTick(time.Minute)
	h.waitStatus(good.GetId(), tasks.StatusSucceeded, 1)
	if n := len(h.runs("bad")); n != 0 {
		t.Fatalf("damaged job ran %d times", n)
	}
}

func TestNewerJobFormatIsUnsupportedNotDamaged(t *testing.T) {
	dir := t.TempDir()
	if err := os.WriteFile(filepath.Join(dir, "future.json"), []byte(`{"format_version": 9, "job": {}}`), 0o600); err != nil {
		t.Fatal(err)
	}
	job, _ := openJobs(t, dir).Get("future")
	if job.GetDefinitionError().GetKind() != queravuev1.TaskErrorKind_TASK_ERROR_KIND_UNSUPPORTED {
		t.Fatalf("definition error = %v", job.GetDefinitionError())
	}
}

func TestHandEditedJobIsPickedUp(t *testing.T) {
	dir := t.TempDir()
	jobs := openJobs(t, dir)
	_, _ = jobs.Create(sampleJob("before"), "j1")
	path := filepath.Join(dir, "j1.json")
	data, _ := os.ReadFile(path)
	edited := strings.Replace(string(data), "before", "after edit", 1)
	if err := os.WriteFile(path, []byte(edited), 0o600); err != nil {
		t.Fatal(err)
	}
	_ = os.Chtimes(path, time.Now().Add(time.Hour), time.Now().Add(time.Hour))
	if err := jobs.Refresh(); err != nil {
		t.Fatal(err)
	}
	if got, _ := jobs.Get("j1"); got.GetName() != "after edit" {
		t.Fatalf("name = %q", got.GetName())
	}
}

func TestUpdateChecksTheExpectedVersion(t *testing.T) {
	jobs := openJobs(t, t.TempDir())
	created, _ := jobs.Create(sampleJob("a"), "j1")
	edit := created
	edit.Name = "b"
	updated, err := jobs.Update(edit, 1)
	if err != nil || updated.GetVersion() != 2 || updated.GetName() != "b" {
		t.Fatalf("update = %v, %v", updated, err)
	}
	if _, err := jobs.Update(edit, 1); !errors.Is(err, tasks.ErrConflict) {
		t.Fatalf("stale update err = %v, want ErrConflict", err)
	}
}

func TestDeleteRemovesTheFileAndRejectsBadIDs(t *testing.T) {
	dir := t.TempDir()
	jobs := openJobs(t, dir)
	_, _ = jobs.Create(sampleJob("a"), "j1")
	if err := jobs.Delete("j1"); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(dir, "j1.json")); !errors.Is(err, os.ErrNotExist) {
		t.Fatal("file survived delete")
	}
	if err := jobs.Delete("../x"); !errors.Is(err, tasks.ErrJobNotFound) {
		t.Fatalf("err = %v", err)
	}
	if _, err := jobs.Create(sampleJob("a"), "../evil"); err == nil {
		t.Fatal("path traversal id accepted")
	}
}

func TestUpdateKeepsTheStoredPin(t *testing.T) {
	jobs := openJobs(t, t.TempDir())
	created, _ := jobs.Create(sampleJob("a"), "j1")
	if _, err := jobs.Mutate("j1", func(j *queravuev1.Job) error { j.Pin = &queravuev1.ConfirmationPin{ContentHash: "real"}; return nil }); err != nil {
		t.Fatal(err)
	}
	edit := created
	edit.Pin = &queravuev1.ConfirmationPin{ContentHash: "forged"}
	updated, err := jobs.Update(edit, 0)
	if err != nil || updated.GetPin().GetContentHash() != "real" {
		t.Fatalf("pin = %v, err = %v", updated.GetPin(), err)
	}
}
