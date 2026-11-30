package main

import (
	"context"
	"embed"
	"encoding/json"
	"flag"
	"fmt"
	"log/slog"
	"os"
	"os/signal"
	"sync"
	"sync/atomic"
	"syscall"
	"time"
)

//go:embed planted.json
var plantedFS embed.FS

const eventRows = 2_000_000

type plantedQuery struct {
	Match      string          `json:"match"`
	Text       string          `json:"text"`
	Command    string          `json:"command"`
	Collection string          `json:"collection"`
	Body       json.RawMessage `json:"body"`
}

type planted struct{ Scan, Join, Sort plantedQuery }

func (p planted) all() map[string]plantedQuery {
	return map[string]plantedQuery{"scan": p.Scan, "join": p.Join, "sort": p.Sort}
}

type runner interface {
	setup(ctx context.Context, rows int, resetStats bool) error
	cheap(ctx context.Context, n int) error
	planted(ctx context.Context, name string, q plantedQuery) error
	close()
}

func main() {
	engineID := flag.String("engine", os.Getenv("ENGINE"), "postgres, mysql, mssql or mongo")
	setupOnly := flag.Bool("setup-only", false, "build the data and reset the statistics, then exit")
	once := flag.Bool("once", false, "run each planted query once after setup, then exit")
	resetStats := flag.Bool("reset-stats", true, "clear the server statistics the monitor reads, so the top 5 holds only this run")
	rows := flag.Int("rows", eventRows, "rows in the events table")
	pause := flag.Duration("pause", time.Second, "pause between runs of one planted query")
	flag.Parse()

	var all map[string]planted
	data, _ := plantedFS.ReadFile("planted.json")
	if err := json.Unmarshal(data, &all); err != nil {
		fatal(err)
	}
	queries, ok := all[*engineID]
	if !ok {
		fatal(fmt.Errorf("unknown engine %q", *engineID))
	}
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	r, err := open(ctx, *engineID)
	if err != nil {
		fatal(err)
	}
	defer r.close()
	slog.Info("setup", "engine", *engineID, "rows", *rows)
	if err := r.setup(ctx, *rows, *resetStats); err != nil {
		fatal(err)
	}
	if *setupOnly {
		return
	}

	var wg sync.WaitGroup
	var failed atomic.Bool
	for name, q := range queries.all() {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for ctx.Err() == nil {
				start := time.Now()
				if err := r.planted(ctx, name, q); err != nil && ctx.Err() == nil {
					slog.Error("planted query failed", "name", name, "err", err)
					failed.Store(true)
				}
				slog.Info("planted", "name", name, "took", time.Since(start).Round(time.Millisecond))
				if *once || sleep(ctx, *pause) {
					return
				}
			}
		}()
	}
	if !*once {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for n := 0; ctx.Err() == nil; n++ {
				if err := r.cheap(ctx, n); err != nil && ctx.Err() == nil {
					slog.Error("cheap query failed", "err", err)
				}
				sleep(ctx, 50*time.Millisecond)
			}
		}()
	}
	wg.Wait()
	slog.Info("stopped")
	if *once && failed.Load() {
		os.Exit(1)
	}
}

func sleep(ctx context.Context, d time.Duration) (cancelled bool) {
	select {
	case <-ctx.Done():
		return true
	case <-time.After(d):
		return false
	}
}

func fatal(err error) {
	slog.Error("workload", "err", err)
	os.Exit(1)
}

func env(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}
