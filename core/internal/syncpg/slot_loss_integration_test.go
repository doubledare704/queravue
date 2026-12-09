//go:build integration

package syncpg_test

import (
	"context"
	"errors"
	"os"
	"testing"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
)

func TestIntegrationLostSlotsRequireRecopy(t *testing.T) {
	if os.Getenv("QV_SYNC_WAL_LOSS_TEST") != "1" {
		t.Skip("set QV_SYNC_WAL_LOSS_TEST=1 for a disposable PostgreSQL server with max_slot_wal_keep_size=32MB")
	}
	ctx := context.Background()
	_, _, cfg, _, sec := setupTwoDatabases(t, "slotloss")
	conn := connectDB(t, cfg, sec)
	if _, err := conn.Exec(ctx, "CREATE TABLE items (id int PRIMARY KEY, value text)"); err != nil {
		t.Fatal(err)
	}
	for _, mode := range []string{"dropped", "wal_lost"} {
		t.Run(mode, func(t *testing.T) {
			source, err := logical.New(logical.Config{EngineConfig: cfg, Secret: sec})
			if err != nil {
				t.Fatal(err)
			}
			spec := changesource.Spec{Handle: "it_" + mode, Tables: []changesource.Table{{Schema: "public", Name: "items"}}}
			if _, err = source.Snapshot(ctx, spec); err != nil {
				t.Fatal(err)
			}
			if err = source.Close(ctx); err != nil {
				t.Fatal(err)
			}
			source, err = logical.New(logical.Config{EngineConfig: cfg, Secret: sec})
			if err != nil {
				t.Fatal(err)
			}
			defer func() { _ = source.Drop(ctx, spec); _ = source.Close(ctx) }()
			slot := logical.SlotName(spec.Handle)
			if mode == "dropped" {
				if _, err = conn.Exec(ctx, "SELECT pg_drop_replication_slot($1)", slot); err != nil {
					t.Fatal(err)
				}
			} else {
				var setting string
				if err = conn.QueryRow(ctx, "SHOW max_slot_wal_keep_size").Scan(&setting); err != nil || setting != "32MB" {
					t.Fatalf("expected 32MB limit, got %q: %v", setting, err)
				}
				for i := 0; i < 6; i++ {
					if _, err = conn.Exec(ctx, "INSERT INTO items SELECT g + $1 * 100000, repeat(md5(g::text), 20) FROM generate_series(1,100000) g", i); err != nil {
						t.Fatal(err)
					}
					if _, err = conn.Exec(ctx, "CHECKPOINT"); err != nil {
						t.Fatal(err)
					}
					var status string
					if err = conn.QueryRow(ctx, "SELECT coalesce(wal_status, '') FROM pg_replication_slots WHERE slot_name=$1", slot).Scan(&status); err != nil {
						t.Fatal(err)
					}
					if status == "lost" {
						t.Log("slot WAL was removed")
						break
					}
					if i == 5 {
						t.Fatalf("slot not lost: %s", status)
					}
				}
			}
			if _, err = source.RetainedBytes(ctx, spec); !errors.Is(err, changesource.ErrRecopyRequired) {
				t.Fatalf("expected re-copy required, got %v", err)
			}
		})
	}
}
