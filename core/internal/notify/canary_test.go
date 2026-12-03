package notify_test

import (
	"bytes"
	"context"
	"log/slog"
	"net/http"
	"strings"
	"sync"
	"testing"
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/notify"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

type lockedBuffer struct {
	mu  sync.Mutex
	buf bytes.Buffer
}

func (b *lockedBuffer) Write(p []byte) (int, error) {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.Write(p)
}

func (b *lockedBuffer) String() string {
	b.mu.Lock()
	defer b.mu.Unlock()
	return b.buf.String()
}

// TestCanaryNeverLeavesCore runs real scheduler runs through the real
// dispatcher and outbox and checks that no canary reaches a log, a webhook,
// Slack or the desktop (ADR 0032 §4, ADR 0033 §1).
func TestCanaryNeverLeavesCore(t *testing.T) {
	const (
		rowCanary      = "CANARY_ROW_VALUE_8472"
		passwordCanary = "CANARY_DB_PASSWORD_5531"
		signingCanary  = "CANARY_SIGNING_SECRET_9917"
		urlCanary      = "CANARY_URL_TOKEN_2203"
		headerCanary   = "CANARY_HEADER_TOKEN_6648"
	)
	canaries := []string{rowCanary, passwordCanary, signingCanary, urlCanary, headerCanary}

	var agentLog lockedBuffer
	logger := slog.New(slog.NewTextHandler(&agentLog, &slog.HandlerOptions{Level: slog.LevelDebug}))
	clock := taskstest.NewFakeClock(epoch)
	runner := &taskstest.FakeRunner{KindValue: tasks.KindScript}
	runner.Func = func(_ context.Context, job tasks.Job, env *tasks.RunEnv) (tasks.RunResult, error) {
		env.Log.Log(tasks.LevelInfo, "statement 1 of 2 (SELECT): 4 rows, 12ms")
		if job.Name == "good" {
			return tasks.RunResult{Summary: tasks.RunSummary{Rows: 4, Statements: 2, OutputPath: "exports/out.csv"}}, nil
		}
		return tasks.RunResult{}, &tasks.RunError{Kind: tasks.ErrorServer, Message: "query failed: password=" + passwordCanary}
	}

	late := &tasks.LateSink{}
	mgr, err := tasks.NewManager(tasks.ManagerConfig{
		ConfigDir: t.TempDir(), StateDir: t.TempDir(), Clock: clock, Runners: []tasks.Runner{runner}, Sink: late, Logger: logger,
		Scheduler: tasks.SchedulerConfig{Jitter: func() float64 { return 0.5 }},
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { mgr.Shutdown(false, 0) })

	hook := newReceiver(t, nil)
	slack := newReceiver(t, nil)
	desktop := &recordingDesktop{}
	channels, err := notify.OpenStore(t.TempDir() + "/channels.json")
	if err != nil {
		t.Fatal(err)
	}
	svc := notify.NewService(notify.Config{
		Channels: channels, Secrets: secrets.NewMemory(), Runs: mgr.Runs, Clock: clock, Desktop: desktop,
		HTTP: rewriteHostFor(map[string]string{"hooks.slack.com": slack.Listener.Addr().String()}), Logger: logger,
	})
	late.Bind(svc)

	plain, err := svc.Save(notify.Channel{Name: "plain", Kind: notify.KindWebhook}, notify.Secrets{
		URL: hook.URL + "/" + urlCanary, Headers: map[string]string{"Authorization": headerCanary}, SigningSecret: signingCanary,
	})
	if err != nil {
		t.Fatal(err)
	}
	verbose, err := svc.Save(notify.Channel{Name: "verbose", Kind: notify.KindWebhook, IncludeErrorMessage: true}, notify.Secrets{
		URL: hook.URL + "/" + urlCanary, SigningSecret: signingCanary,
	})
	if err != nil {
		t.Fatal(err)
	}
	slackCh, err := svc.Save(notify.Channel{Name: "slack", Kind: notify.KindSlack}, notify.Secrets{URL: "https://hooks.slack.com/services/" + urlCanary})
	if err != nil {
		t.Fatal(err)
	}

	for _, name := range []string{"good", "bad"} {
		_, err := mgr.Jobs.Create(&queravuev1.Job{
			Name: name, Enabled: true, ConnectionId: "conn-" + name, Kind: queravuev1.JobKind_JOB_KIND_SCRIPT,
			Spec: &queravuev1.Job_Script{Script: &queravuev1.ScriptSpec{Source: &queravuev1.ScriptSpec_InlineText{InlineText: "SELECT '" + rowCanary + "'"}}},
			Triggers: []*queravuev1.Trigger{{Id: "t1", Enabled: true, Schedule: &queravuev1.Trigger_Interval{
				Interval: &queravuev1.IntervalSchedule{EverySeconds: 60, Anchor: timestamppb.New(epoch)}}}},
			Policy: &queravuev1.JobPolicy{Retry: &queravuev1.RetryPolicy{MaxAttempts: 1}},
			Notify: []*queravuev1.NotifyRule{
				rule("desktop", onFailure, onSuccess), rule(plain.ID, onFailure, onSuccess),
				rule(verbose.ID, onFailure, onSuccess), rule(slackCh.ID, onFailure, onSuccess),
			},
		}, "job-"+name)
		if err != nil {
			t.Fatal(err)
		}
	}

	ctx := context.Background()
	if err := mgr.Start(ctx); err != nil {
		t.Fatal(err)
	}
	clock.Advance(time.Minute)
	mgr.Scheduler.Tick(ctx)
	waitFor(t, "both runs to finish", func() bool {
		runs, _, _ := mgr.Runs.ListRuns(ctx, tasks.RunFilter{Limit: 10})
		done := 0
		for _, r := range runs {
			if r.Status == tasks.StatusSucceeded || r.Status == tasks.StatusFailed {
				done++
			}
		}
		return done == 2
	})
	waitFor(t, "notifications to be queued", func() bool {
		due, _ := mgr.Runs.DueOutbox(ctx, clock.Now(), 100)
		return len(due) == 8
	})
	svc.DeliverDue(ctx)

	if got := len(hook.got()); got != 4 {
		t.Fatalf("webhook requests = %d, want 4 (2 channels x 2 runs)", got)
	}
	if got := len(slack.got()); got != 2 {
		t.Fatalf("slack requests = %d, want 2", got)
	}
	if got := len(desktop.got()); got != 2 {
		t.Fatalf("desktop notifications = %d, want 2", got)
	}

	var haystacks []string
	for _, r := range append(hook.got(), slack.got()...) {
		haystacks = append(haystacks, string(r.Body))
	}
	for _, n := range desktop.got() {
		title, body := notify.DesktopText(n)
		haystacks = append(haystacks, title, body)
	}
	runs, _, _ := mgr.Runs.ListRuns(ctx, tasks.RunFilter{Limit: 10})
	for _, r := range runs {
		lines, _ := mgr.Runs.Lines(ctx, r.ID, 0, 1000)
		for _, line := range lines {
			haystacks = append(haystacks, line.Message)
		}
	}
	haystacks = append(haystacks, agentLog.String())

	for _, canary := range canaries {
		for i, hay := range haystacks {
			if strings.Contains(hay, canary) {
				t.Errorf("canary %s found in output %d: %.300s", canary, i, hay)
			}
		}
	}

	for _, r := range hook.got() {
		if r.Header.Get(notify.HeaderSignature) == "" {
			t.Error("a webhook request was not signed")
		}
		if got := r.Header.Get("Authorization"); got != "" && got != headerCanary {
			t.Errorf("Authorization header %q", got)
		}
	}
}

func waitFor(t *testing.T, what string, cond func() bool) {
	t.Helper()
	deadline := time.Now().Add(5 * time.Second)
	for !cond() {
		if time.Now().After(deadline) {
			t.Fatalf("timed out waiting for %s", what)
		}
		time.Sleep(5 * time.Millisecond)
	}
}

type multiHostRewriter map[string]string

func (m multiHostRewriter) RoundTrip(req *http.Request) (*http.Response, error) {
	clone := req.Clone(req.Context())
	if addr, ok := m[req.URL.Hostname()]; ok {
		clone.URL.Scheme, clone.URL.Host = "http", addr
	}
	return http.DefaultTransport.RoundTrip(clone)
}

func rewriteHostFor(hosts map[string]string) *http.Client {
	return &http.Client{Transport: multiHostRewriter(hosts), CheckRedirect: func(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }}
}
