package notify_test

import (
	"context"
	"encoding/json"
	"net/http"
	"strconv"
	"testing"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/notify"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func (f *fixture) emit(job *queravuev1.Job, n tasks.Notification) {
	f.svc.Emit(context.Background(), job, n)
}

func (f *fixture) deliverNow() { f.svc.DeliverDue(context.Background()) }

func TestWebhookDeliveryIsSigned(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, nil)
	ch := f.webhook(rcv.URL, "s3cret", false)
	f.emit(jobWithRules("job1", rule(ch.ID, onFailure)), failedRun("run1"))
	f.deliverNow()

	reqs := rcv.got()
	if len(reqs) != 1 {
		t.Fatalf("requests = %d", len(reqs))
	}
	r := reqs[0]
	ts := r.Header.Get(notify.HeaderTimestamp)
	if want := notify.Sign("s3cret", ts, r.Body); r.Header.Get(notify.HeaderSignature) != want {
		t.Fatalf("signature %q, want %q", r.Header.Get(notify.HeaderSignature), want)
	}
	if ts != strconv.FormatInt(epoch.Unix(), 10) {
		t.Fatalf("timestamp %q", ts)
	}
	if r.Header.Get(notify.HeaderIdempotencyKey) == "" || r.Header.Get("Content-Type") != "application/json" {
		t.Fatalf("headers %v", r.Header)
	}
	d := f.deliveries("run1")
	if len(d) != 1 || d[0].Status != queravuev1.DeliveryStatus_DELIVERY_STATUS_SENT || d[0].ChannelName != "hook" || d[0].Attempts != 1 {
		t.Fatalf("deliveries %v", d)
	}
}

func TestUnsignedWhenNoSecret(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, nil)
	ch := f.webhook(rcv.URL, "", false)
	f.emit(jobWithRules("job1", rule(ch.ID, onFailure)), failedRun("run1"))
	f.deliverNow()
	if h := rcv.got()[0].Header; h.Get(notify.HeaderSignature) != "" || h.Get(notify.HeaderTimestamp) != "" {
		t.Fatalf("unexpected signature headers %v", h)
	}
}

func TestRetriesWithBackoffAndSameIdempotencyKey(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, func(call int, w http.ResponseWriter) {
		if call < 3 {
			w.WriteHeader(http.StatusBadGateway)
		}
	})
	ch := f.webhook(rcv.URL, "", false)
	f.emit(jobWithRules("job1", rule(ch.ID, onFailure)), failedRun("run1"))

	f.deliverNow()
	f.deliverNow()
	if len(rcv.got()) != 1 {
		t.Fatalf("must wait for the backoff, got %d requests", len(rcv.got()))
	}
	f.clock.Advance(9 * time.Second)
	f.deliverNow()
	if len(rcv.got()) != 1 {
		t.Fatal("retried before 10 s")
	}
	f.clock.Advance(time.Second)
	f.deliverNow()
	if len(rcv.got()) != 2 {
		t.Fatalf("requests = %d, want 2 after 10 s", len(rcv.got()))
	}
	f.clock.Advance(20 * time.Second)
	f.deliverNow()

	reqs := rcv.got()
	if len(reqs) != 3 {
		t.Fatalf("requests = %d, want 3 after 10 s and 20 s", len(reqs))
	}
	key := reqs[0].Header.Get(notify.HeaderIdempotencyKey)
	for _, r := range reqs {
		if r.Header.Get(notify.HeaderIdempotencyKey) != key {
			t.Fatal("the Idempotency-Key changed between attempts")
		}
	}
	d := f.deliveries("run1")[0]
	if d.Status != queravuev1.DeliveryStatus_DELIVERY_STATUS_SENT || d.Attempts != 3 || d.LastHttpStatus != 200 {
		t.Fatalf("delivery %v", d)
	}
}

func TestGivesUpAfterFiveAttempts(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, func(_ int, w http.ResponseWriter) { w.WriteHeader(http.StatusInternalServerError) })
	ch := f.webhook(rcv.URL, "", false)
	f.emit(jobWithRules("job1", rule(ch.ID, onFailure)), failedRun("run1"))
	for i := 0; i < 8; i++ {
		f.deliverNow()
		f.clock.Advance(15 * time.Minute)
	}
	if n := len(rcv.got()); n != notify.MaxAttempts {
		t.Fatalf("requests = %d, want %d", n, notify.MaxAttempts)
	}
	d := f.deliveries("run1")[0]
	if d.Status != queravuev1.DeliveryStatus_DELIVERY_STATUS_FAILED || d.Attempts != notify.MaxAttempts {
		t.Fatalf("delivery %v", d)
	}
}

func TestBackoffDoublesToTenMinutes(t *testing.T) {
	want := []time.Duration{10 * time.Second, 20 * time.Second, 40 * time.Second, 80 * time.Second, 160 * time.Second, 320 * time.Second, 10 * time.Minute, 10 * time.Minute, 10 * time.Minute}
	for i, w := range want {
		if got := notify.Backoff(i + 1); got != w {
			t.Errorf("Backoff(%d) = %s, want %s", i+1, got, w)
		}
	}
}

func TestTooManyRequestsHonoursRetryAfter(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, func(call int, w http.ResponseWriter) {
		if call == 1 {
			w.Header().Set("Retry-After", "120")
			w.WriteHeader(http.StatusTooManyRequests)
		}
	})
	ch := f.webhook(rcv.URL, "", false)
	f.emit(jobWithRules("job1", rule(ch.ID, onFailure)), failedRun("run1"))
	f.deliverNow()
	f.clock.Advance(119 * time.Second)
	f.deliverNow()
	if len(rcv.got()) != 1 {
		t.Fatal("retried before Retry-After elapsed")
	}
	f.clock.Advance(time.Second)
	f.deliverNow()
	if len(rcv.got()) != 2 {
		t.Fatalf("requests = %d, want a retry after Retry-After", len(rcv.got()))
	}
}

func TestFinalClientErrors(t *testing.T) {
	for _, tc := range []struct {
		status int
		final  bool
	}{{400, true}, {401, true}, {404, true}, {410, true}, {408, false}, {429, false}, {500, false}, {301, true}} {
		t.Run(strconv.Itoa(tc.status), func(t *testing.T) {
			f := newFixture(t)
			rcv := newReceiver(t, func(_ int, w http.ResponseWriter) {
				if tc.status == 301 {
					w.Header().Set("Location", "http://127.0.0.1:1/elsewhere")
				}
				w.WriteHeader(tc.status)
			})
			ch := f.webhook(rcv.URL, "", false)
			f.emit(jobWithRules("job1", rule(ch.ID, onFailure)), failedRun("run1"))
			f.deliverNow()
			status := f.deliveries("run1")[0].Status
			if tc.final && status != queravuev1.DeliveryStatus_DELIVERY_STATUS_FAILED {
				t.Fatalf("status %d: %v, want FAILED", tc.status, status)
			}
			if !tc.final && status != queravuev1.DeliveryStatus_DELIVERY_STATUS_PENDING {
				t.Fatalf("status %d: %v, want PENDING", tc.status, status)
			}
			if len(rcv.got()) != 1 {
				t.Fatalf("a redirect or retry was followed: %d requests", len(rcv.got()))
			}
		})
	}
}

func TestExpiresAfter24Hours(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, nil)
	ch := f.webhook(rcv.URL, "", false)
	f.emit(jobWithRules("job1", rule(ch.ID, onFailure)), failedRun("run1"))
	f.clock.Advance(notify.Expiry)
	f.deliverNow()
	if len(rcv.got()) != 0 {
		t.Fatal("an expired notification was sent")
	}
	if s := f.deliveries("run1")[0].Status; s != queravuev1.DeliveryStatus_DELIVERY_STATUS_FAILED {
		t.Fatalf("status %v, want FAILED", s)
	}
}

func TestOutboxSurvivesRestart(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, func(call int, w http.ResponseWriter) {
		if call == 1 {
			w.WriteHeader(http.StatusServiceUnavailable)
		}
	})
	ch := f.webhook(rcv.URL, "k", false)
	f.emit(jobWithRules("job1", rule(ch.ID, onFailure)), failedRun("run1"))
	f.deliverNow()

	if err := f.runs.Close(); err != nil {
		t.Fatal(err)
	}
	runs, err := tasks.OpenRunStore(f.dir+"/tasks.db", quiet())
	if err != nil {
		t.Fatal(err)
	}
	f.runs = runs
	t.Cleanup(func() { _ = runs.Close() })
	f.open()

	f.clock.Advance(10 * time.Second)
	f.deliverNow()
	if len(rcv.got()) != 2 {
		t.Fatalf("requests = %d, want the retry after restart", len(rcv.got()))
	}
	if s := f.deliveries("run1")[0].Status; s != queravuev1.DeliveryStatus_DELIVERY_STATUS_SENT {
		t.Fatalf("status %v", s)
	}
}

func TestWorkerLoopDeliversOnWake(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, nil)
	ch := f.webhook(rcv.URL, "", false)
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	go func() { f.svc.Run(ctx); close(done) }()
	t.Cleanup(func() { cancel(); <-done })

	f.emit(jobWithRules("job1", rule(ch.ID, onFailure)), failedRun("run1"))
	deadline := time.Now().Add(5 * time.Second)
	for len(rcv.got()) == 0 && time.Now().Before(deadline) {
		time.Sleep(10 * time.Millisecond)
	}
	if len(rcv.got()) != 1 {
		t.Fatal("the worker did not deliver")
	}
}

func TestRulesSelectChannelsAndEvents(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, nil)
	ch := f.webhook(rcv.URL, "", false)
	job := jobWithRules("job1", rule(ch.ID, onSuccess), rule("desktop", onFailure, onMissed))

	f.emit(job, succeededRun("run1"))
	f.emit(job, failedRun("run2"))
	missed := failedRun("run3")
	missed.Event, missed.Status = tasks.EventMissed, tasks.StatusMissed
	f.emit(job, missed)
	f.deliverNow()

	if len(rcv.got()) != 1 {
		t.Fatalf("webhook got %d, want only the success", len(rcv.got()))
	}
	got := map[string]bool{}
	for _, n := range f.desktop.got() {
		got[n.RunID] = true
	}
	if len(got) != 2 || !got["run2"] || !got["run3"] {
		t.Fatalf("desktop got %v", got)
	}
}

func TestFailureRateLimitAndHeldBackCount(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, nil)
	ch := f.webhook(rcv.URL, "", false)
	job := jobWithRules("job1", rule(ch.ID, onFailure, onSuccess))

	for i := 0; i < 4; i++ {
		f.emit(job, failedRun("run"+strconv.Itoa(i)))
		f.clock.Advance(time.Minute)
	}
	f.emit(job, succeededRun("ok"))
	f.deliverNow()
	if got := len(rcv.got()); got != 2 {
		t.Fatalf("sent %d, want the first failure and the success (success is never limited)", got)
	}
	if s := f.deliveries("run1")[0].Status; s != queravuev1.DeliveryStatus_DELIVERY_STATUS_SUPPRESSED {
		t.Fatalf("status %v, want SUPPRESSED", s)
	}

	f.clock.Advance(notify.FailureInterval)
	f.emit(job, failedRun("later"))
	f.deliverNow()
	var body struct {
		HeldBack int `json:"held_back"`
	}
	reqs := rcv.got()
	if err := json.Unmarshal(reqs[len(reqs)-1].Body, &body); err != nil || body.HeldBack != 3 {
		t.Fatalf("held_back = %d (%v), want 3", body.HeldBack, err)
	}
}

func TestFailureLimitIsPerJobAndChannel(t *testing.T) {
	f := newFixture(t)
	f.emit(jobWithRules("job1", rule("desktop", onFailure)), failedRun("a"))
	other := failedRun("b")
	other.JobID = "job2"
	f.emit(jobWithRules("job2", rule("desktop", onFailure)), other)
	f.deliverNow()
	if len(f.desktop.got()) != 2 {
		t.Fatalf("desktop got %d, want one per job", len(f.desktop.got()))
	}
}

func TestDesktopFailureIsRetried(t *testing.T) {
	f := newFixture(t)
	f.desktop.err = context.DeadlineExceeded
	f.emit(jobWithRules("job1", rule("desktop", onFailure)), failedRun("run1"))
	f.deliverNow()
	if s := f.deliveries("run1")[0].Status; s != queravuev1.DeliveryStatus_DELIVERY_STATUS_PENDING {
		t.Fatalf("status %v", s)
	}
}

func TestSlackDelivery(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, nil)
	f.client = rewriteHost(rcv.Listener.Addr().String())
	f.open()
	ch, err := f.svc.Save(notify.Channel{Name: "slack", Kind: notify.KindSlack}, notify.Secrets{URL: "https://hooks.slack.com/services/T/B/X"})
	if err != nil {
		t.Fatal(err)
	}
	f.emit(jobWithRules("job1", rule(ch.ID, onFailure)), failedRun("run1"))
	f.deliverNow()
	reqs := rcv.got()
	if len(reqs) != 1 {
		t.Fatalf("requests = %d", len(reqs))
	}
	var body struct {
		Text   string           `json:"text"`
		Blocks []map[string]any `json:"blocks"`
	}
	if err := json.Unmarshal(reqs[0].Body, &body); err != nil || body.Text == "" || len(body.Blocks) != 1 {
		t.Fatalf("slack body %s (%v)", reqs[0].Body, err)
	}
	if reqs[0].Header.Get(notify.HeaderSignature) != "" {
		t.Fatal("Slack requests are not signed")
	}
}

func TestChannelDeletionDropsSecretsAndQueuedDeliveries(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, nil)
	ch := f.webhook(rcv.URL, "sig", false)
	f.emit(jobWithRules("job1", rule(ch.ID, onFailure)), failedRun("run1"))
	var removed string
	f2 := notify.NewService(notify.Config{
		Channels: f.channels, Secrets: f.secrets, Runs: f.runs, Clock: f.clock, Desktop: f.desktop, Logger: quiet(),
		OnChannelDeleted: func(id string) { removed = id },
	})
	if err := f2.Delete(context.Background(), ch.ID); err != nil {
		t.Fatal(err)
	}
	if removed != ch.ID {
		t.Fatal("rules were not cleaned up")
	}
	f2.DeliverDue(context.Background())
	if len(rcv.got()) != 0 || len(f.deliveries("run1")) != 0 {
		t.Fatal("queued deliveries survived the channel")
	}
	for _, slot := range []string{"url", "signing"} {
		if _, err := f.secrets.Get("task-channel:" + ch.ID + ":" + slot); err == nil {
			t.Fatalf("secret %s still stored", slot)
		}
	}
}

func TestOutboxIsCapped(t *testing.T) {
	f := newFixture(t)
	for i := 0; i < tasks.OutboxCap+25; i++ {
		f.emit(jobWithRules("job1", rule("desktop", onSuccess)), succeededRun("r"+strconv.Itoa(i)))
	}
	due, err := f.runs.DueOutbox(context.Background(), f.clock.Now(), 5000)
	if err != nil {
		t.Fatal(err)
	}
	if len(due) != tasks.OutboxCap {
		t.Fatalf("outbox rows = %d, want %d", len(due), tasks.OutboxCap)
	}
	if due[0].RunID != "r25" {
		t.Fatalf("oldest kept row is %s, want r25", due[0].RunID)
	}
}
