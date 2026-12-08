package tasks_test

import (
	"context"
	"database/sql"
	"errors"
	"path/filepath"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func TestV1RunStoreMigratesAndRestoresOnlyMatchingSyncSpecs(t *testing.T) {
	ctx := context.Background()
	path := filepath.Join(t.TempDir(), "tasks.db")
	db, err := sql.Open("sqlite", path)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := db.Exec(`CREATE TABLE meta(key TEXT PRIMARY KEY,value TEXT NOT NULL); INSERT INTO meta VALUES('format_version','1')`); err != nil {
		t.Fatal(err)
	}
	if err := db.Close(); err != nil {
		t.Fatal(err)
	}
	store, err := tasks.OpenRunStore(path, nil)
	if err != nil {
		t.Fatal(err)
	}
	committed := time.Now().Truncate(time.Millisecond)
	if err := store.Checkpoints("job", "spec-a").Save(ctx, "opaque", committed); err != nil {
		t.Fatal(err)
	}
	if err := store.Close(); err != nil {
		t.Fatal(err)
	}
	store, err = tasks.OpenRunStore(path, nil)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = store.Close() }()
	if cp, at, err := store.Checkpoints("job", "spec-a").Read(ctx); err != nil || cp != "opaque" || !committed.Equal(at) {
		t.Fatalf("restored = %s %v %v", cp, at, err)
	}
	if _, err := store.Checkpoints("job", "spec-b").Load(ctx); !errors.Is(err, changesource.ErrRecopyRequired) {
		t.Fatalf("mismatched spec read = %v", err)
	}
	if err := store.Checkpoints("job", "spec-b").Save(ctx, "replacement", committed); !errors.Is(err, changesource.ErrRecopyRequired) {
		t.Fatalf("mismatched spec write = %v", err)
	}
}
