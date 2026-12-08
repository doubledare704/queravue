package notify

import (
	"encoding/json"
	"fmt"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

// PayloadSchema names the webhook body format.
const PayloadSchema = "queravue.run.v1"

type payloadJob struct {
	ID   string `json:"id"`
	Name string `json:"name"`
	Kind string `json:"kind"`
}

type payloadRun struct {
	ID          string `json:"id"`
	Status      string `json:"status"`
	Attempt     int    `json:"attempt"`
	Trigger     string `json:"trigger"`
	ScheduledAt string `json:"scheduled_at,omitempty"`
	StartedAt   string `json:"started_at,omitempty"`
	FinishedAt  string `json:"finished_at,omitempty"`
	DurationMS  int64  `json:"duration_ms"`
}

type payloadError struct {
	Kind    string `json:"kind"`
	Text    string `json:"text"`
	Message string `json:"message,omitempty"`
}

type payloadSummary struct {
	Rows       uint64 `json:"rows"`
	Bytes      uint64 `json:"bytes"`
	Statements uint32 `json:"statements"`
	OutputPath string `json:"output_path,omitempty"`
}

type webhookPayload struct {
	Schema   string         `json:"schema"`
	Event    string         `json:"event"`
	Title    string         `json:"title,omitempty"`
	Detail   string         `json:"detail,omitempty"`
	Job      payloadJob     `json:"job"`
	Run      payloadRun     `json:"run"`
	Error    *payloadError  `json:"error,omitempty"`
	Summary  payloadSummary `json:"summary"`
	HeldBack int            `json:"held_back,omitempty"`
}

var triggerNames = map[queravuev1.RunTriggerKind]string{
	queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_CRON:     "cron",
	queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_INTERVAL: "interval",
	queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_ONCE:     "once",
	queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_CATCH_UP: "catch_up",
	queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_MANUAL:   "manual",
}

func formatTime(t time.Time) string {
	if t.IsZero() {
		return ""
	}
	return t.UTC().Format(time.RFC3339)
}

// relativeOutput keeps only a path relative to its root; anything absolute or
// escaping is reduced to its file name.
func relativeOutput(path string) string {
	if path == "" {
		return ""
	}
	clean := filepath.ToSlash(filepath.Clean(path))
	if filepath.IsAbs(path) || strings.HasPrefix(clean, "/") || clean == ".." || strings.HasPrefix(clean, "../") ||
		(len(clean) > 1 && clean[1] == ':') || strings.Contains(path, `\`) {
		return path[strings.LastIndexAny(path, `/\`)+1:]
	}
	return clean
}

// BuildWebhookPayload renders the queravue.run.v1 body. The engine message is
// included only when includeMessage is set, redacted and cut.
func BuildWebhookPayload(n tasks.Notification, includeMessage bool) ([]byte, error) {
	p := webhookPayload{
		Schema: PayloadSchema, Event: string(n.Event), Title: n.Title, Detail: n.Detail,
		Job: payloadJob{ID: n.JobID, Name: n.JobName, Kind: string(n.JobKind)},
		Run: payloadRun{
			ID: n.RunID, Status: string(n.Status), Attempt: n.Attempt, Trigger: triggerNames[n.Trigger],
			ScheduledAt: formatTime(n.ScheduledAt), StartedAt: formatTime(n.StartedAt), FinishedAt: formatTime(n.FinishedAt),
			DurationMS: n.Duration.Milliseconds(),
		},
		Summary:  payloadSummary{Rows: n.Summary.Rows, Bytes: n.Summary.Bytes, Statements: n.Summary.Statements, OutputPath: relativeOutput(n.Summary.OutputPath)},
		HeldBack: n.HeldBack,
	}
	if n.ErrorKind != "" {
		p.Error = &payloadError{Kind: string(n.ErrorKind), Text: ErrorText(string(n.ErrorKind))}
		if includeMessage && n.ErrorMessage != "" {
			p.Error.Message = RedactMessage(n.ErrorMessage)
		}
	}
	body, err := json.Marshal(p)
	if err != nil {
		return nil, fmt.Errorf("notify: encode webhook payload: %w", err)
	}
	return body, nil
}

func statusWord(s tasks.Status) string {
	switch s {
	case tasks.StatusSucceeded:
		return "succeeded"
	case tasks.StatusNeedsAttention:
		return "needs attention"
	case tasks.StatusFailed:
		return "failed"
	case tasks.StatusTimedOut:
		return "timed out"
	case tasks.StatusInterrupted:
		return "was interrupted"
	case tasks.StatusAbandoned:
		return "was abandoned"
	case tasks.StatusMissed:
		return "missed a run"
	}
	return string(s)
}

func durationText(d time.Duration) string {
	switch {
	case d <= 0:
		return ""
	case d < time.Second:
		return d.Round(time.Millisecond).String()
	case d < time.Minute:
		return d.Round(100 * time.Millisecond).String()
	}
	return d.Round(time.Second).String()
}

// DesktopText is the title and body of a desktop notification: the job name
// (or notification title when set), status, optional detail and duration.
func DesktopText(n tasks.Notification) (title, body string) {
	title = n.JobName
	if n.Title != "" {
		title = n.Title
	}
	body = statusWord(n.Status)
	if n.Detail != "" {
		body = n.Detail + " (" + body + ")"
	}
	if d := durationText(n.Duration); d != "" {
		body += " in " + d
	}
	if n.HeldBack > 0 {
		body += " (" + strconv.Itoa(n.HeldBack) + " more held back)"
	}
	return title, body
}

// BuildSlackPayload renders a short text and one block.
func BuildSlackPayload(n tasks.Notification) ([]byte, error) {
	title, status := DesktopText(n)
	fields := []map[string]string{
		{"type": "mrkdwn", "text": "*Job*\n" + slackEscape(title)},
		{"type": "mrkdwn", "text": "*Status*\n" + slackEscape(status)},
	}
	if out := relativeOutput(n.Summary.OutputPath); out != "" {
		fields = append(fields, map[string]string{"type": "mrkdwn", "text": "*Output*\n" + slackEscape(out)})
	}
	body, err := json.Marshal(map[string]any{
		"text":   "Queravue: " + slackEscape(title) + " " + slackEscape(status),
		"blocks": []any{map[string]any{"type": "section", "fields": fields}},
	})
	if err != nil {
		return nil, fmt.Errorf("notify: encode slack payload: %w", err)
	}
	return body, nil
}

func slackEscape(s string) string {
	return strings.NewReplacer("&", "&amp;", "<", "&lt;", ">", "&gt;").Replace(s)
}
