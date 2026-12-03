package notify_test

import (
	"context"
	"io"
	"log/slog"
	"net/http"
	"net/http/httptest"
	"path/filepath"
	"sync"
	"testing"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/notify"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
	"github.com/doubledare704/queravue/core/internal/tasks/taskstest"
)

var epoch = time.Date(2026, 12, 1, 10, 0, 0, 0, time.UTC)

type recordedRequest struct {
	Header http.Header
	Body   []byte
}

type receiver struct {
	*httptest.Server
	mu       sync.Mutex
	requests []recordedRequest
	respond  func(call int, w http.ResponseWriter)
}

func newReceiver(t *testing.T, respond func(call int, w http.ResponseWriter)) *receiver {
	t.Helper()
	r := &receiver{respond: respond}
	r.Server = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, req *http.Request) {
		body, _ := io.ReadAll(req.Body)
		r.mu.Lock()
		r.requests = append(r.requests, recordedRequest{Header: req.Header.Clone(), Body: body})
		call := len(r.requests)
		r.mu.Unlock()
		if r.respond != nil {
			r.respond(call, w)
		}
	}))
	t.Cleanup(r.Close)
	return r
}

func (r *receiver) got() []recordedRequest {
	r.mu.Lock()
	defer r.mu.Unlock()
	return append([]recordedRequest(nil), r.requests...)
}

type recordingDesktop struct {
	mu    sync.Mutex
	items []tasks.Notification
	err   error
}

func (d *recordingDesktop) Notify(_ context.Context, n tasks.Notification) error {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.items = append(d.items, n)
	return d.err
}

func (d *recordingDesktop) got() []tasks.Notification {
	d.mu.Lock()
	defer d.mu.Unlock()
	return append([]tasks.Notification(nil), d.items...)
}

type fixture struct {
	t        *testing.T
	clock    *taskstest.FakeClock
	runs     *tasks.RunStore
	channels *notify.Store
	secrets  *secrets.Memory
	desktop  *recordingDesktop
	svc      *notify.Service
	dir      string
	client   *http.Client
}

func quiet() *slog.Logger { return slog.New(slog.NewTextHandler(io.Discard, nil)) }

func newFixture(t *testing.T) *fixture {
	t.Helper()
	f := &fixture{t: t, clock: taskstest.NewFakeClock(epoch), secrets: secrets.NewMemory(), desktop: &recordingDesktop{}, dir: t.TempDir()}
	runs, err := tasks.OpenRunStore(filepath.Join(f.dir, "tasks.db"), quiet())
	if err != nil {
		t.Fatal(err)
	}
	f.runs = runs
	t.Cleanup(func() { _ = f.runs.Close() })
	f.open()
	return f
}

func (f *fixture) open() {
	f.t.Helper()
	channels, err := notify.OpenStore(filepath.Join(f.dir, "channels.json"))
	if err != nil {
		f.t.Fatal(err)
	}
	f.channels = channels
	f.svc = notify.NewService(notify.Config{
		Channels: channels, Secrets: f.secrets, Runs: f.runs, Clock: f.clock, Desktop: f.desktop, HTTP: f.client, Logger: quiet(),
	})
}

func (f *fixture) webhook(url, signing string, includeMessage bool) notify.Channel {
	f.t.Helper()
	ch, err := f.svc.Save(notify.Channel{Name: "hook", Kind: notify.KindWebhook, IncludeErrorMessage: includeMessage},
		notify.Secrets{URL: url, SigningSecret: signing})
	if err != nil {
		f.t.Fatal(err)
	}
	return ch
}

func jobWithRules(id string, rules ...*queravuev1.NotifyRule) *queravuev1.Job {
	return &queravuev1.Job{Id: id, Name: "nightly", Notify: rules}
}

func rule(channelID string, events ...queravuev1.NotifyEvent) *queravuev1.NotifyRule {
	return &queravuev1.NotifyRule{ChannelId: channelID, Events: events}
}

const (
	onFailure = queravuev1.NotifyEvent_NOTIFY_EVENT_FAILURE
	onSuccess = queravuev1.NotifyEvent_NOTIFY_EVENT_SUCCESS
	onMissed  = queravuev1.NotifyEvent_NOTIFY_EVENT_MISSED
)

func failedRun(runID string) tasks.Notification {
	return tasks.Notification{
		Event: tasks.EventFailure, JobID: "job1", JobName: "nightly", JobKind: tasks.KindExport, RunID: runID,
		Status: tasks.StatusFailed, Attempt: 1, ErrorKind: tasks.ErrorServer, ErrorMessage: "boom",
		Trigger: queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_CRON, ScheduledAt: epoch, StartedAt: epoch, FinishedAt: epoch.Add(2 * time.Second),
		Duration: 2 * time.Second, Summary: tasks.RunSummary{Rows: 10, Bytes: 200, OutputPath: "daily/out.csv"},
	}
}

func succeededRun(runID string) tasks.Notification {
	n := failedRun(runID)
	n.Event, n.Status, n.ErrorKind, n.ErrorMessage = tasks.EventSuccess, tasks.StatusSucceeded, "", ""
	return n
}

func (f *fixture) deliveries(runID string) []*queravuev1.NotificationDelivery {
	f.t.Helper()
	d, err := f.svc.Deliveries(context.Background(), runID)
	if err != nil {
		f.t.Fatal(err)
	}
	return d
}
