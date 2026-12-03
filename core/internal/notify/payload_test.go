package notify_test

import (
	"bytes"
	"encoding/json"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/notify"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

type httpWriter = http.ResponseWriter

func readFile(t *testing.T, path string) string {
	t.Helper()
	data, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	return string(data)
}

func golden(t *testing.T, name string, got []byte) {
	t.Helper()
	var pretty bytes.Buffer
	if err := json.Indent(&pretty, got, "", "  "); err != nil {
		t.Fatal(err)
	}
	pretty.WriteByte('\n')
	path := filepath.Join("testdata", name)
	if os.Getenv("UPDATE_GOLDEN") != "" {
		if err := os.WriteFile(path, pretty.Bytes(), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	if want := readFile(t, path); want != pretty.String() {
		t.Fatalf("%s differs:\n%s\nwant:\n%s", name, pretty.String(), want)
	}
}

func TestWebhookPayloadGoldens(t *testing.T) {
	failure := failedRun("run-1")
	failure.ErrorMessage = "connect to postgres://admin:hunter2@db.internal:5432/app failed; password=hunter2 in /Users/alice/secret/file.sql"
	failure.HeldBack = 3
	success := succeededRun("run-2")
	success.Trigger = queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_MANUAL
	missed := failedRun("run-3")
	missed.Event, missed.Status, missed.ErrorKind, missed.ErrorMessage = tasks.EventMissed, tasks.StatusMissed, "", ""
	missed.StartedAt, missed.FinishedAt, missed.Duration = time.Time{}, time.Time{}, 0
	missed.Trigger = queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_CATCH_UP

	for name, tc := range map[string]struct {
		n       tasks.Notification
		message bool
	}{
		"webhook_failure.json":              {failure, false},
		"webhook_failure_with_message.json": {failure, true},
		"webhook_success.json":              {success, false},
		"webhook_missed.json":               {missed, false},
	} {
		body, err := notify.BuildWebhookPayload(tc.n, tc.message)
		if err != nil {
			t.Fatal(err)
		}
		golden(t, name, body)
		for _, forbidden := range []string{"hunter2", "postgres://", "/Users/alice", "db.internal"} {
			if bytes.Contains(body, []byte(forbidden)) {
				t.Errorf("%s contains %q", name, forbidden)
			}
		}
	}
}

func TestSlackPayloadGolden(t *testing.T) {
	n := failedRun("run-1")
	n.JobName = "nightly <export> & more"
	body, err := notify.BuildSlackPayload(n)
	if err != nil {
		t.Fatal(err)
	}
	golden(t, "slack_failure.json", body)
}

func TestOutputPathIsNeverAbsolute(t *testing.T) {
	for _, path := range []string{"/Users/alice/exports/a.csv", `C:\Users\alice\a.csv`, "../../etc/passwd"} {
		n := succeededRun("r")
		n.Summary.OutputPath = path
		body, _ := notify.BuildWebhookPayload(n, false)
		for _, leak := range []string{"Users", "alice", "etc", ".."} {
			if strings.Contains(string(body), leak) {
				t.Errorf("path %q leaks %q: %s", path, leak, body)
			}
		}
	}
}

func TestRedactMessage(t *testing.T) {
	got := notify.RedactMessage("dial tcp: mongodb+srv://u:p@host/db refused; token=abc123 sslpassword: 'x y'\n at /var/lib/app/data.db")
	for _, leak := range []string{"mongodb", "u:p", "abc123", "x y", "/var/lib"} {
		if strings.Contains(got, leak) {
			t.Errorf("%q leaks %q", got, leak)
		}
	}
	if long := notify.RedactMessage(strings.Repeat("é", 500)); len([]rune(long)) > 301 {
		t.Fatalf("not cut: %d runes", len([]rune(long)))
	}
}

func TestDesktopText(t *testing.T) {
	title, body := notify.DesktopText(failedRun("r"))
	if title != "nightly" || body != "failed in 2s" {
		t.Fatalf("%q %q", title, body)
	}
	held := failedRun("r")
	held.HeldBack = 2
	if _, body := notify.DesktopText(held); body != "failed in 2s (2 more held back)" {
		t.Fatalf("%q", body)
	}
}
