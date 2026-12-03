package notify_test

import (
	"errors"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/notify"
)

func TestValidateURL(t *testing.T) {
	for _, tc := range []struct {
		kind notify.Kind
		url  string
		ok   bool
	}{
		{notify.KindWebhook, "https://example.com/hook", true},
		{notify.KindWebhook, "http://example.com/hook", false},
		{notify.KindWebhook, "http://localhost:8080/hook", true},
		{notify.KindWebhook, "http://127.0.0.1:8080/hook", true},
		{notify.KindWebhook, "http://[::1]:8080/hook", true},
		{notify.KindWebhook, "http://127.0.0.1.evil.com/hook", false},
		{notify.KindWebhook, "ftp://example.com/hook", false},
		{notify.KindWebhook, "https://user:pw@example.com/hook", false},
		{notify.KindWebhook, "https:///nohost", false},
		{notify.KindWebhook, "not a url", false},
		{notify.KindSlack, "https://hooks.slack.com/services/T/B/X", true},
		{notify.KindSlack, "https://HOOKS.SLACK.COM/services/T/B/X", true},
		{notify.KindSlack, "http://hooks.slack.com/services/T/B/X", false},
		{notify.KindSlack, "https://hooks.slack.com.evil.com/services/T/B/X", false},
		{notify.KindSlack, "https://evil.com/hooks.slack.com", false},
		{notify.KindSlack, "http://localhost:8080/", false},
		{notify.KindDesktop, "https://example.com", false},
	} {
		err := notify.ValidateURL(tc.kind, tc.url)
		if (err == nil) != tc.ok {
			t.Errorf("%s %q: err = %v, want ok=%v", tc.kind, tc.url, err, tc.ok)
		}
		if err != nil && !errors.Is(err, notify.ErrInvalidChannel) {
			t.Errorf("%s %q: error is not ErrInvalidChannel", tc.kind, tc.url)
		}
	}
}

func TestValidateHeaders(t *testing.T) {
	good := map[string]string{"Authorization": "Bearer x", "X-Team": "data"}
	if err := notify.ValidateHeaders(good); err != nil {
		t.Fatal(err)
	}
	for _, bad := range []map[string]string{
		{"Host": "evil"}, {"content-length": "1"}, {"Idempotency-Key": "x"}, {"X-Queravue-Signature": "x"},
		{"Bad Name": "x"}, {"X": "a\r\nInjected: 1"}, {"": "x"},
	} {
		if err := notify.ValidateHeaders(bad); err == nil {
			t.Errorf("%v accepted", bad)
		}
	}
}

func TestSaveValidatesAndNeverReturnsSecrets(t *testing.T) {
	f := newFixture(t)
	if _, err := f.svc.Save(notify.Channel{Name: "x", Kind: notify.KindWebhook}, notify.Secrets{}); err == nil {
		t.Fatal("a webhook without a URL was saved")
	}
	if _, err := f.svc.Save(notify.Channel{Name: "x", Kind: notify.KindWebhook}, notify.Secrets{URL: "http://example.com"}); err == nil {
		t.Fatal("plain http was saved")
	}
	if _, err := f.svc.Save(notify.Channel{Name: "x", Kind: notify.KindDesktop}, notify.Secrets{URL: "https://example.com"}); err == nil {
		t.Fatal("a desktop channel took a URL")
	}
	for _, c := range f.channels.List() {
		if c.Kind != notify.KindDesktop {
			t.Fatalf("a rejected channel was stored: %v", c)
		}
	}

	ch, err := f.svc.Save(notify.Channel{Name: "ok", Kind: notify.KindWebhook}, notify.Secrets{
		URL: "https://example.com/hook", Headers: map[string]string{"Authorization": "tok"}, SigningSecret: "sig",
	})
	if err != nil || !ch.HasURL || !ch.HasHeaders || !ch.HasSigningSecret {
		t.Fatalf("saved = %+v, %v", ch, err)
	}
	updated, err := f.svc.Save(notify.Channel{ID: ch.ID, Name: "renamed", Kind: notify.KindWebhook}, notify.Secrets{})
	if err != nil || !updated.HasURL || !updated.HasSigningSecret || updated.Name != "renamed" {
		t.Fatalf("an update without secrets must keep them: %+v, %v", updated, err)
	}
	cleared, err := f.svc.Save(notify.Channel{ID: ch.ID, Name: "renamed", Kind: notify.KindWebhook}, notify.Secrets{Clear: true, URL: "https://example.com/new"})
	if err != nil || !cleared.HasURL || cleared.HasHeaders || cleared.HasSigningSecret {
		t.Fatalf("clear then set: %+v, %v", cleared, err)
	}
	if _, err := f.svc.Save(notify.Channel{ID: ch.ID, Name: "x", Kind: notify.KindSlack}, notify.Secrets{}); err == nil {
		t.Fatal("the kind of a channel changed")
	}
	if _, err := f.svc.Save(notify.Channel{ID: "missing", Name: "x", Kind: notify.KindDesktop}, notify.Secrets{}); !errors.Is(err, notify.ErrChannelNotFound) {
		t.Fatalf("err = %v", err)
	}
}

func TestChannelFileHoldsNoSecrets(t *testing.T) {
	f := newFixture(t)
	f.webhook("https://example.com/hook?token=URLSECRET", "SIGNSECRET", false)
	data := readFile(t, f.dir+"/channels.json")
	for _, secret := range []string{"URLSECRET", "SIGNSECRET", "example.com"} {
		if strings.Contains(data, secret) {
			t.Fatalf("channels.json contains %q", secret)
		}
	}
}

func TestTestChannelSendsSample(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, nil)
	ch := f.webhook(rcv.URL, "", false)
	res, err := f.svc.Test(t.Context(), ch.ID)
	if err != nil || !res.Delivered || res.HTTPStatus != 200 {
		t.Fatalf("%+v, %v", res, err)
	}
	res, err = f.svc.Test(t.Context(), "desktop")
	if err != nil || !res.Delivered || len(f.desktop.got()) != 1 {
		t.Fatalf("%+v, %v", res, err)
	}
	if _, err := f.svc.Test(t.Context(), "missing"); !errors.Is(err, notify.ErrChannelNotFound) {
		t.Fatalf("err = %v", err)
	}
}

func TestTestChannelReportsHTTPFailure(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, func(_ int, w httpWriter) { w.WriteHeader(403) })
	ch := f.webhook(rcv.URL, "", false)
	res, _ := f.svc.Test(t.Context(), ch.ID)
	if res.Delivered || res.HTTPStatus != 403 || res.Err == nil {
		t.Fatalf("%+v", res)
	}
	if strings.Contains(res.Err.Error(), rcv.URL) {
		t.Fatal("the error leaks the URL")
	}
}
