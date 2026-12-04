package notify_test

import (
	"errors"
	"testing"

	"github.com/doubledare704/queravue/core/internal/notify"
	"github.com/doubledare704/queravue/core/internal/secrets"
)

type hookSecrets struct {
	secrets.Store
	onSet func(ref, value string) error
}

func (h *hookSecrets) Set(ref, value string) error {
	if h.onSet != nil {
		if err := h.onSet(ref, value); err != nil {
			return err
		}
	}
	return h.Store.Set(ref, value)
}

func TestSaveSlackNormalizesAndPersistsOnce(t *testing.T) {
	f := newFixture(t)
	var seenInStoreDuringSet bool
	hs := &hookSecrets{
		Store: f.secrets,
		onSet: func(_, _ string) error {
			for _, c := range f.channels.List() {
				if c.Kind == notify.KindSlack {
					seenInStoreDuringSet = true
				}
			}
			return nil
		},
	}
	svc := notify.NewService(notify.Config{
		Channels: f.channels, Secrets: hs, Runs: f.runs, Clock: f.clock, Desktop: f.desktop, Logger: quiet(),
	})

	ch, err := svc.Save(
		notify.Channel{Name: "ops", Kind: notify.KindSlack, IncludeErrorMessage: true},
		notify.Secrets{URL: "https://hooks.slack.com/services/T/B/X"},
	)
	if err != nil {
		t.Fatal(err)
	}
	if seenInStoreDuringSet {
		t.Fatal("channel was persisted to store before secrets were written (double-persist)")
	}
	if ch.IncludeErrorMessage {
		t.Fatal("Slack channel kept IncludeErrorMessage=true")
	}
	stored, ok := f.channels.Get(ch.ID)
	if !ok || stored.IncludeErrorMessage {
		t.Fatalf("stored channel = %+v, ok=%v", stored, ok)
	}
}

func TestSaveUpdateClearPreservesExistingSecretsOnSetFailure(t *testing.T) {
	f := newFixture(t)
	ch, err := f.svc.Save(notify.Channel{Name: "hook", Kind: notify.KindWebhook}, notify.Secrets{
		URL: "https://example.com/old", Headers: map[string]string{"Authorization": "Bearer old"}, SigningSecret: "old-sig",
	})
	if err != nil {
		t.Fatal(err)
	}

	setErr := errors.New("keychain locked")
	hs := &hookSecrets{
		Store: f.secrets,
		onSet: func(_, _ string) error { return setErr },
	}
	svc := notify.NewService(notify.Config{
		Channels: f.channels, Secrets: hs, Runs: f.runs, Clock: f.clock, Desktop: f.desktop, Logger: quiet(),
	})

	_, err = svc.Save(
		notify.Channel{ID: ch.ID, Name: "hook", Kind: notify.KindWebhook},
		notify.Secrets{Clear: true, URL: "https://example.com/new"},
	)
	if !errors.Is(err, setErr) {
		t.Fatalf("err = %v, want %v", err, setErr)
	}

	for _, tc := range []struct {
		slot string
		want string
	}{
		{"url", "https://example.com/old"},
		{"headers", `{"Authorization":"Bearer old"}`},
		{"signing", "old-sig"},
	} {
		got, err := f.secrets.Get("task-channel:" + ch.ID + ":" + tc.slot)
		if err != nil || got != tc.want {
			t.Errorf("slot %s = %q, %v; want %q", tc.slot, got, err, tc.want)
		}
	}
}

func TestLoadTargetRejectsCorruptHeaders(t *testing.T) {
	f := newFixture(t)
	rcv := newReceiver(t, nil)
	ch, err := f.svc.Save(notify.Channel{Name: "hook", Kind: notify.KindWebhook}, notify.Secrets{
		URL: rcv.URL, Headers: map[string]string{"X-Team": "data"},
	})
	if err != nil {
		t.Fatal(err)
	}
	if err := f.secrets.Set("task-channel:"+ch.ID+":headers", "{not-json"); err != nil {
		t.Fatal(err)
	}
	res, err := f.svc.Test(t.Context(), ch.ID)
	if err != nil {
		t.Fatal(err)
	}
	if res.Delivered || res.Err == nil {
		t.Fatalf("expected header decode error, got %+v", res)
	}
}
