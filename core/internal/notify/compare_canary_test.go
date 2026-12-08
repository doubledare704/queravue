package notify_test

import (
	"context"
	"fmt"
	"log/slog"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"google.golang.org/protobuf/types/known/timestamppb"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/notify"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

type noopSink struct{}

func (noopSink) Columns([]engine.Column) error { return nil }
func (noopSink) Batch([][]engine.Value) error  { return nil }

func TestCompareRowCanaryNeverLeavesCore(t *testing.T) {
	const rowCanary = "CANARY_COMPARE_VALUE_4917"

	dir := t.TempDir()
	srcPath := filepath.Join(dir, "src.db")
	tgtPath := filepath.Join(dir, "tgt.db")
	seed := func(path, val string) {
		cfg := engine.Config{EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: path, sqlite.ParamCreateIfMissing: "true"}}
		conn, err := sqlite.New().Connect(context.Background(), cfg, engine.Secret{})
		if err != nil {
			t.Fatal(err)
		}
		defer func() { _ = conn.Close() }()
		ex, _ := engine.As[engine.Executor](conn)
		for _, q := range []string{
			"CREATE TABLE items (id integer PRIMARY KEY, secret_note text)",
			fmt.Sprintf("INSERT INTO items VALUES (1, '%s')", val),
		} {
			if _, err := ex.Execute(context.Background(), engine.Statement{SQL: q}, noopSink{}); err != nil {
				t.Fatal(err)
			}
		}
	}
	seed(srcPath, rowCanary)
	seed(tgtPath, "different")

	reg, err := engine.NewRegistry(sqlite.New())
	if err != nil {
		t.Fatal(err)
	}
	connSvc := connections.NewService(reg, connections.NewFileStore(dir), secrets.NewMemory())
	src, err := connSvc.Create(context.Background(), connections.Connection{
		Name: "src-conn", EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: srcPath},
	}, nil)
	if err != nil {
		t.Fatal(err)
	}
	tgt, err := connSvc.Create(context.Background(), connections.Connection{
		Name: "tgt-conn", EngineID: sqlite.ID, Params: map[string]string{sqlite.ParamPath: tgtPath},
	}, nil)
	if err != nil {
		t.Fatal(err)
	}

	var agentLog lockedBuffer
	logger := slog.New(slog.NewTextHandler(&agentLog, &slog.HandlerOptions{Level: slog.LevelDebug}))
	clock := taskstest.NewFakeClock(epoch)
	stateDir := t.TempDir()
	late := &tasks.LateSink{}
	mgr, err := tasks.NewManager(tasks.ManagerConfig{
		ConfigDir: t.TempDir(), StateDir: stateDir, Clock: clock, Sink: late, Logger: logger,
		Runners: tasks.DefaultRunners(tasks.RunnerDeps{Connections: connSvc, Roots: tasks.NewOutputRoots(dir, dir), StateDir: stateDir}),
	})
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { mgr.Shutdown(false, 0) })

	hook := newReceiver(t, nil)
	slack := newReceiver(t, nil)
	desktop := &recordingDesktop{}
	channels, err := notify.OpenStore(filepath.Join(dir, "channels.json"))
	if err != nil {
		t.Fatal(err)
	}
	svc := notify.NewService(notify.Config{
		Channels: channels, Secrets: secrets.NewMemory(), Runs: mgr.Runs, Clock: clock, Desktop: desktop,
		HTTP: rewriteHostFor(map[string]string{"hooks.slack.com": slack.Listener.Addr().String()}), Logger: logger,
	})
	late.Bind(svc)

	wh, err := svc.Save(notify.Channel{Name: "wh", Kind: notify.KindWebhook}, notify.Secrets{URL: hook.URL})
	if err != nil {
		t.Fatal(err)
	}
	sl, err := svc.Save(notify.Channel{Name: "sl", Kind: notify.KindSlack}, notify.Secrets{URL: "https://hooks.slack.com/services/test"})
	if err != nil {
		t.Fatal(err)
	}

	_, err = mgr.Jobs.Create(&queravuev1.Job{
		Name: "canary-compare", Enabled: true, Kind: queravuev1.JobKind_JOB_KIND_COMPARE,
		Triggers: []*queravuev1.Trigger{{Id: "t1", Enabled: true, Schedule: &queravuev1.Trigger_Interval{
			Interval: &queravuev1.IntervalSchedule{EverySeconds: 60, Anchor: timestamppb.New(epoch)},
		}}},
		Notify: []*queravuev1.NotifyRule{rule("desktop", onSuccess), rule(wh.ID, onSuccess), rule(sl.ID, onSuccess)},
		Spec: &queravuev1.Job_Compare{Compare: &queravuev1.CompareSpec{
			SourceConnectionId: src.ID, TargetConnectionId: tgt.ID,
			Data: true, NotifyOnDrift: true, DriftThreshold: 0,
			Pairs: []*queravuev1.TablePair{{
				Source: &queravuev1.TableRef{Table: "items"},
				Target: &queravuev1.TableRef{Table: "items"},
			}},
		}},
	}, "canary-compare")
	if err != nil {
		t.Fatal(err)
	}

	ctx := context.Background()
	if err := mgr.Start(ctx); err != nil {
		t.Fatal(err)
	}
	clock.Advance(time.Minute)
	mgr.Scheduler.Tick(ctx)
	waitFor(t, "compare run to succeed", func() bool {
		runs, _, _ := mgr.Runs.ListRuns(ctx, tasks.RunFilter{Limit: 10})
		return len(runs) == 1 && runs[0].Status == tasks.StatusSucceeded
	})
	waitFor(t, "3 notifications queued", func() bool {
		due, _ := mgr.Runs.DueOutbox(ctx, clock.Now(), 10)
		return len(due) == 3
	})
	svc.DeliverDue(ctx)

	if len(hook.got()) != 1 || len(slack.got()) != 1 || len(desktop.got()) != 1 {
		t.Fatalf("deliveries hook=%d slack=%d desktop=%d, want 1 each", len(hook.got()), len(slack.got()), len(desktop.got()))
	}
	title, body := notify.DesktopText(desktop.got()[0])
	if !strings.Contains(title, "src-conn") || !strings.Contains(title, "tgt-conn") || !strings.Contains(body, "changed=1") {
		t.Fatalf("unexpected desktop text: title=%q body=%q", title, body)
	}

	haystacks := []string{string(hook.got()[0].Body), string(slack.got()[0].Body), title, body, agentLog.String()}
	runs, _, _ := mgr.Runs.ListRuns(ctx, tasks.RunFilter{Limit: 10})
	lines, _ := mgr.Runs.Lines(ctx, runs[0].ID, 0, 100)
	for _, l := range lines {
		haystacks = append(haystacks, l.Message)
	}
	for i, h := range haystacks {
		if strings.Contains(h, rowCanary) {
			t.Fatalf("row canary leaked in output %d: %.300s", i, h)
		}
	}
}
