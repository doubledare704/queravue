package connections

import (
	"context"
	"errors"
	"testing"
)

func TestOpenConfig(t *testing.T) {
	env := newEnv(t)
	ctx := context.Background()

	if _, _, _, err := env.svc.OpenConfig(ctx, "missing"); !errors.Is(err, ErrNotFound) {
		t.Fatalf("missing OpenConfig err = %v, want ErrNotFound", err)
	}

	pw := "top-secret"
	created, err := env.svc.Create(ctx, Connection{
		Name:     "db",
		EngineID: "fake",
		Params:   map[string]string{"host": "db.internal"},
	}, &pw)
	if err != nil {
		t.Fatalf("Create: %v", err)
	}

	cfg, sec, release, err := env.svc.OpenConfig(ctx, created.ID)
	if err != nil {
		t.Fatalf("OpenConfig: %v", err)
	}
	if release != nil {
		release()
	}
	if cfg.EngineID != "fake" || cfg.Param("host", "") != "db.internal" {
		t.Fatalf("unexpected cfg: %+v", cfg)
	}
	if sec.Reveal() != pw {
		t.Fatalf("secret mismatch")
	}
}
