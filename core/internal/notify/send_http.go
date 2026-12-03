package notify

import (
	"bytes"
	"context"
	"crypto/hmac"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"strconv"
	"time"
)

const (
	httpTimeout      = 10 * time.Second
	maxResponseDrain = 4 << 10
	userAgent        = "Queravue-Notifier/1"
)

// Header names Queravue sets on webhook requests.
const (
	HeaderIdempotencyKey = "Idempotency-Key"
	HeaderTimestamp      = "X-Queravue-Timestamp"
	HeaderSignature      = "X-Queravue-Signature"
)

func newHTTPClient() *http.Client {
	return &http.Client{Timeout: httpTimeout, CheckRedirect: noRedirects}
}

// Sign returns "sha256=<hex hmac>" over "timestamp.body".
func Sign(secret, timestamp string, body []byte) string {
	mac := hmac.New(sha256.New, []byte(secret))
	mac.Write([]byte(timestamp))
	mac.Write([]byte("."))
	mac.Write(body)
	return "sha256=" + hex.EncodeToString(mac.Sum(nil))
}

type target struct {
	url           string
	headers       map[string]string
	signingSecret string
}

// sendOutcome is the result of one HTTP attempt.
type sendOutcome struct {
	httpStatus int
	retryAfter time.Duration
	final      bool
	err        error
}

func (o sendOutcome) delivered() bool { return o.err == nil }

func post(ctx context.Context, client *http.Client, kind Kind, t target, deliveryID string, body []byte, now time.Time) sendOutcome {
	if err := ValidateURL(kind, t.url); err != nil {
		return sendOutcome{final: true, err: err}
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, t.url, bytes.NewReader(body))
	if err != nil {
		return sendOutcome{final: true, err: fmt.Errorf("build request: %w", err)}
	}
	for name, value := range t.headers {
		req.Header.Set(name, value)
	}
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("User-Agent", userAgent)
	req.Header.Set(HeaderIdempotencyKey, deliveryID)
	if kind == KindWebhook && t.signingSecret != "" {
		ts := strconv.FormatInt(now.Unix(), 10)
		req.Header.Set(HeaderTimestamp, ts)
		req.Header.Set(HeaderSignature, Sign(t.signingSecret, ts, body))
	}
	resp, err := client.Do(req)
	if err != nil {
		return sendOutcome{err: fmt.Errorf("request failed: %w", unwrapURLError(err))}
	}
	defer func() { _ = resp.Body.Close() }()
	_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, maxResponseDrain))
	out := sendOutcome{httpStatus: resp.StatusCode}
	switch {
	case resp.StatusCode >= 200 && resp.StatusCode < 300:
	case resp.StatusCode == http.StatusTooManyRequests:
		out.err = fmt.Errorf("receiver answered %d", resp.StatusCode)
		out.retryAfter = parseRetryAfter(resp.Header.Get("Retry-After"), now)
	case resp.StatusCode == http.StatusRequestTimeout || resp.StatusCode >= 500:
		out.err = fmt.Errorf("receiver answered %d", resp.StatusCode)
	default:
		out.err = fmt.Errorf("receiver answered %d", resp.StatusCode)
		out.final = true
	}
	return out
}

// unwrapURLError drops the request URL from a transport error: the URL is a secret.
func unwrapURLError(err error) error {
	var urlErr *url.Error
	if errors.As(err, &urlErr) {
		return urlErr.Err
	}
	return err
}

func parseRetryAfter(value string, now time.Time) time.Duration {
	if value == "" {
		return 0
	}
	if secs, err := strconv.Atoi(value); err == nil && secs > 0 {
		return time.Duration(secs) * time.Second
	}
	if at, err := http.ParseTime(value); err == nil && at.After(now) {
		return at.Sub(now)
	}
	return 0
}
