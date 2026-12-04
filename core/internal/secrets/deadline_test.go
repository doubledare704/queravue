package secrets

import (
	"context"
	"errors"
	"testing"
	"time"
)

type fakeStore struct {
	Memory
	get func(ref string) (string, error)
}

func (f *fakeStore) Get(ref string) (string, error) { return f.get(ref) }

type fakeContextStore struct {
	fakeStore
	sawCancel chan struct{}
}

func (f *fakeContextStore) GetContext(ctx context.Context, _ string) (string, error) {
	<-ctx.Done()
	close(f.sawCancel)
	return "", errors.New("signal: killed")
}

func TestDeadlineGet(t *testing.T) {
	block := make(chan struct{})
	defer close(block)
	tests := []struct {
		name    string
		get     func(string) (string, error)
		want    string
		wantErr error
	}{
		{"value", func(string) (string, error) { return "s3cret", nil }, "s3cret", nil},
		{"not found passes through", func(string) (string, error) { return "", ErrNotFound }, "", ErrNotFound},
		{"blocked read times out", func(string) (string, error) { <-block; return "", nil }, "", ErrLocked},
		{"locked collection", func(string) (string, error) {
			return "", errors.New("failed to unlock correct collection '/org/freedesktop/secrets/collection/login'")
		}, "", ErrLocked},
		{"missing provider", func(string) (string, error) {
			return "", errors.New(`exec: "secret-tool": executable file not found in $PATH`)
		}, "", ErrLocked},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			store := WithDeadline(&fakeStore{get: tt.get}, 50*time.Millisecond)
			got, err := store.Get("ref")
			if got != tt.want || !errors.Is(err, tt.wantErr) {
				t.Fatalf("Get = %q, %v; want %q, %v", got, err, tt.want, tt.wantErr)
			}
		})
	}
}

func TestDeadlineOtherErrorsAreNotLocked(t *testing.T) {
	boom := errors.New("disk on fire")
	store := WithDeadline(&fakeStore{get: func(string) (string, error) { return "", boom }}, time.Second)
	if _, err := store.Get("ref"); !errors.Is(err, boom) || errors.Is(err, ErrLocked) {
		t.Fatalf("err = %v, want the original error only", err)
	}
}

func TestDeadlineCancelsContextGetter(t *testing.T) {
	inner := &fakeContextStore{sawCancel: make(chan struct{})}
	store := WithDeadline(inner, 30*time.Millisecond)
	if _, err := store.Get("ref"); !errors.Is(err, ErrLocked) {
		t.Fatalf("err = %v, want ErrLocked", err)
	}
	select {
	case <-inner.sawCancel:
	case <-time.After(time.Second):
		t.Fatal("reader was not cancelled")
	}
}

func TestDeadlineWritesPassThrough(t *testing.T) {
	mem := NewMemory()
	store := WithDeadline(mem, time.Second)
	if err := store.Set("a", "b"); err != nil {
		t.Fatal(err)
	}
	if got, _ := mem.Get("a"); got != "b" {
		t.Fatalf("inner value = %q", got)
	}
}

func TestDeadlineRecoversPanic(t *testing.T) {
	store := WithDeadline(&fakeStore{get: func(string) (string, error) { panic("boom") }}, time.Second)
	if _, err := store.Get("ref"); err == nil {
		t.Fatal("expected error from panicking store")
	}
}
