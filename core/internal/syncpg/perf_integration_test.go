//go:build integration

package syncpg_test

import (
	"context"
	"errors"
	"log/slog"
	"os"
	"slices"
	"strconv"
	"sync"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/engine/enginetest"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
	"github.com/doubledare704/queravue/core/internal/syncpg"
)

func skipUnlessSyncPerf(t *testing.T) {
	t.Helper()
	if os.Getenv("SYNC_PERF") == "" {
		t.Skip("set SYNC_PERF=1 to run the sync perf tests")
	}
}

func perfEnvInt(key string, fallback int) int {
	if v, err := strconv.Atoi(os.Getenv(key)); err == nil && v > 0 {
		return v
	}
	return fallback
}

type syncRig struct {
	t       *testing.T
	src     *logical.Source
	spec    changesource.Spec
	applier *syncpg.Applier
	cp      *syncpg.MemoryCheckpointStore
	srcCfg  func() *pgx.Conn
	dstCfg  func() *pgx.Conn
	cancel  context.CancelFunc
	done    chan error
	running bool
}

func newSyncRig(t *testing.T) *syncRig {
	t.Helper()
	_, _, srcCfg, dstCfg, sec := setupTwoDatabases(t, "syncperf")
	ctx := context.Background()
	srcConn, dstConn := connectDB(t, srcCfg, sec), connectDB(t, dstCfg, sec)
	const ddl = `CREATE TABLE public.items (id integer PRIMARY KEY, name text NOT NULL, qty integer NOT NULL)`
	for _, c := range []*pgx.Conn{srcConn, dstConn} {
		if _, err := c.Exec(ctx, ddl); err != nil {
			t.Fatal(err)
		}
	}
	if _, err := srcConn.Exec(ctx, "INSERT INTO public.items SELECT g, 'init_'||g, g FROM generate_series(-4999, 0) g"); err != nil {
		t.Fatal(err)
	}
	log := slog.New(slog.DiscardHandler)
	src, err := logical.New(logical.Config{EngineConfig: srcCfg, Secret: sec, Logger: log})
	if err != nil {
		t.Fatal(err)
	}
	tbl := changesource.Table{Schema: "public", Name: "items"}
	spec := changesource.Spec{Handle: "perf_sync", Tables: []changesource.Table{tbl}}
	t.Cleanup(func() { _ = src.Drop(context.Background(), spec); _ = src.Close(context.Background()) })
	resolved, err := syncpg.ResolveMappings(ctx, srcConn, dstConn, []syncpg.TablePair{{Source: tbl, Target: tbl}})
	if err != nil {
		t.Fatal(err)
	}
	waves, err := syncpg.OrderByForeignKeys(ctx, dstConn, resolved)
	if err != nil {
		t.Fatal(err)
	}
	snap, err := src.Snapshot(ctx, spec)
	if err != nil {
		t.Fatal(err)
	}
	dstPGX, _ := logical.BuildPGXConfig(dstCfg, sec)
	if _, err := syncpg.InitialCopy(ctx, src, dstPGX, snap, waves, log); err != nil {
		t.Fatal(err)
	}
	cp := &syncpg.MemoryCheckpointStore{}
	_ = cp.Save(ctx, snap.Start, time.Now())
	applier, err := syncpg.NewApplier(syncpg.ApplierConfig{
		TargetConn: dstConn, SourceConn: srcConn, ReplayDeletes: true, Checkpoints: cp,
		Ack:    func(ctx context.Context, c changesource.Checkpoint) error { return src.Acknowledge(ctx, spec, c) },
		Tables: resolved, Logger: log,
	})
	if err != nil {
		t.Fatal(err)
	}
	rig := &syncRig{
		t: t, src: src, spec: spec, applier: applier, cp: cp,
		srcCfg: func() *pgx.Conn { return connectDB(t, srcCfg, sec) },
		dstCfg: func() *pgx.Conn { return connectDB(t, dstCfg, sec) },
	}
	t.Cleanup(rig.pause)
	return rig
}

func (r *syncRig) start() {
	from, err := r.cp.Load(context.Background())
	if err != nil {
		r.t.Fatal(err)
	}
	ctx, cancel := context.WithCancel(context.Background())
	r.cancel, r.done, r.running = cancel, make(chan error, 1), true
	go func() { r.done <- r.applier.Run(ctx, r.src, r.spec, from) }()
}

func (r *syncRig) pause() {
	if !r.running {
		return
	}
	r.running = false
	r.cancel()
	if err := <-r.done; err != nil && !errors.Is(err, context.Canceled) {
		r.t.Errorf("applier: %v", err)
	}
}

func percentile(sorted []time.Duration, p float64) time.Duration {
	if len(sorted) == 0 {
		return 0
	}
	return sorted[min(int(float64(len(sorted))*p), len(sorted)-1)]
}

type paced struct {
	rate      int
	committed int
	commitAt  []time.Time
	mu        sync.Mutex
}

// write commits rate/10 inserts every 100 ms for the duration, ids continuing from the committed count.
func (p *paced) write(t *testing.T, conn *pgx.Conn, d time.Duration) {
	t.Helper()
	per := p.rate / 10
	tick := time.NewTicker(100 * time.Millisecond)
	defer tick.Stop()
	deadline := time.Now().Add(d)
	for now := range tick.C {
		if now.After(deadline) {
			return
		}
		if _, err := conn.Exec(context.Background(), "INSERT INTO public.items SELECT g, 'v_'||g, g FROM generate_series($1::int, $2::int) g",
			p.committed+1, p.committed+per); err != nil {
			t.Fatal(err)
		}
		p.mu.Lock()
		p.committed += per
		p.commitAt = append(p.commitAt, time.Now())
		p.mu.Unlock()
	}
}

// lags polls the target and returns, per batch, the delay between source commit and first sight on the target.
func (p *paced) lags(ctx context.Context, t *testing.T, conn *pgx.Conn, stop <-chan struct{}) []time.Duration {
	t.Helper()
	per := p.rate / 10
	var out []time.Duration
	for {
		var maxID int
		if err := conn.QueryRow(ctx, "SELECT COALESCE(max(id), 0) FROM public.items").Scan(&maxID); err != nil {
			if ctx.Err() == nil {
				t.Error(err)
			}
			return out
		}
		seen := time.Now()
		p.mu.Lock()
		for len(out) < len(p.commitAt) && (len(out)+1)*per <= maxID {
			out = append(out, seen.Sub(p.commitAt[len(out)]))
		}
		drained := len(out) == len(p.commitAt) && p.committed > 0
		p.mu.Unlock()
		select {
		case <-stop:
			if drained {
				return out
			}
		default:
		}
		time.Sleep(20 * time.Millisecond)
	}
}

func TestIntegrationPerfSyncPaced(t *testing.T) {
	skipUnlessSyncPerf(t)
	rate, seconds := perfEnvInt("SYNC_PERF_RATE", 1000), perfEnvInt("SYNC_PERF_SECONDS", 600)
	rig := newSyncRig(t)
	writer, reader := rig.srcCfg(), rig.dstCfg()
	sampler := enginetest.StartRSSSampler(t)
	rig.start()
	p := &paced{rate: rate}
	stop := make(chan struct{})
	lagCh := make(chan []time.Duration, 1)
	pollCtx, stopPolling := context.WithCancel(context.Background())
	var polled sync.WaitGroup
	polled.Add(1)
	go func() { defer polled.Done(); lagCh <- p.lags(pollCtx, t, reader, stop) }()
	t.Cleanup(func() { stopPolling(); polled.Wait() })
	start := time.Now()
	p.write(t, writer, time.Duration(seconds)*time.Second)
	writeEnd := time.Since(start)
	appliedAtStop := int(rig.applier.Stats().Applied)
	close(stop)
	var lags []time.Duration
	select {
	case lags = <-lagCh:
	case <-time.After(2 * time.Minute):
		t.Fatal("target did not drain within 2 minutes of the writer stopping")
	}
	rig.pause()
	baseline, peak := sampler.Stop()
	slices.Sort(lags)
	commitRate := float64(p.committed) / writeEnd.Seconds()
	applyRate := float64(appliedAtStop) / writeEnd.Seconds()
	backlogAtStop := p.committed - appliedAtStop
	t.Logf("PERF sync observed commit_rate=%.0f/s apply_rate=%.0f/s backlog_at_writer_stop=%d changes", commitRate, applyRate, backlogAtStop)
	if commitRate < 0.95*float64(rate) || applyRate < 0.95*float64(rate) || backlogAtStop > rate {
		t.Errorf("did not sustain %d/s: committed %.0f/s, applied %.0f/s, backlog %d at writer stop", rate, commitRate, applyRate, backlogAtStop)
	}
	t.Logf("PERF sync paced rate=%d/s duration=%.0fs changes=%d lag_p50=%s lag_p95=%s lag_max=%s rss_baseline=%.1fMiB rss_peak=%.1fMiB rss_growth=%.1fMiB",
		rate, writeEnd.Seconds(), p.committed, percentile(lags, 0.5).Round(time.Millisecond), percentile(lags, 0.95).Round(time.Millisecond),
		lags[len(lags)-1].Round(time.Millisecond), baseline, peak, peak-baseline)
	if percentile(lags, 0.95) > 2*time.Second {
		t.Errorf("p95 lag %s, budget 2s", percentile(lags, 0.95))
	}
	if peak-baseline > 30 {
		t.Errorf("core RSS grew %.1f MiB, budget 30 MiB", peak-baseline)
	}
}

func TestIntegrationPerfSyncBacklogThroughput(t *testing.T) {
	skipUnlessSyncPerf(t)
	n := perfEnvInt("SYNC_PERF_BACKLOG", 500000)
	rig := newSyncRig(t)
	writer := rig.srcCfg()
	ctx := context.Background()
	const txRows = 1000
	for lo := 1; lo <= n*3/5; lo += txRows {
		if _, err := writer.Exec(ctx, "INSERT INTO public.items SELECT g, 'ins_'||g, g FROM generate_series($1::int, $2::int) g", lo, min(lo+txRows-1, n*3/5)); err != nil {
			t.Fatal(err)
		}
	}
	for lo := 1; lo <= n/5; lo += txRows {
		if _, err := writer.Exec(ctx, "UPDATE public.items SET qty = qty + 1 WHERE id BETWEEN $1 AND $2", lo, min(lo+txRows-1, n/5)); err != nil {
			t.Fatal(err)
		}
	}
	for lo := n/5 + 1; lo <= n*2/5; lo += txRows {
		if _, err := writer.Exec(ctx, "DELETE FROM public.items WHERE id BETWEEN $1 AND $2", lo, min(lo+txRows-1, n*2/5)); err != nil {
			t.Fatal(err)
		}
	}
	sampler := enginetest.StartRSSSampler(t)
	start := time.Now()
	rig.start()
	for rig.applier.Stats().Applied < uint64(n) {
		if time.Since(start) > 10*time.Minute {
			t.Fatalf("applied %d of %d in 10 minutes", rig.applier.Stats().Applied, n)
		}
		time.Sleep(20 * time.Millisecond)
	}
	elapsed := time.Since(start)
	rig.pause()
	baseline, peak := sampler.Stop()
	t.Logf("PERF sync backlog changes=%d wall=%.1fs rate=%.0f/s rss_growth=%.1fMiB", n, elapsed.Seconds(), float64(n)/elapsed.Seconds(), peak-baseline)
	if float64(n)/elapsed.Seconds() < 5000 {
		t.Errorf("%.0f changes/s, budget 5000", float64(n)/elapsed.Seconds())
	}
}

func TestIntegrationPerfSyncPausedTargetRetainedWAL(t *testing.T) {
	skipUnlessSyncPerf(t)
	rate, seconds := perfEnvInt("SYNC_PERF_RATE", 1000), perfEnvInt("SYNC_PERF_PAUSE_SECONDS", 120)
	rig := newSyncRig(t)
	writer := rig.srcCfg()
	ctx := context.Background()
	rig.start()
	p := &paced{rate: rate}
	p.write(t, writer, 10*time.Second)
	for deadline := time.Now().Add(time.Minute); rig.applier.Stats().Applied < uint64(p.committed); {
		if time.Now().After(deadline) {
			t.Fatal("target did not catch up before the pause")
		}
		time.Sleep(20 * time.Millisecond)
	}
	rig.pause()
	before, err := rig.src.RetainedBytes(ctx, rig.spec)
	if err != nil {
		t.Fatal(err)
	}
	first := p.committed
	for elapsed := 0; elapsed < seconds; elapsed += 30 {
		p.write(t, writer, 30*time.Second)
		retained, err := rig.src.RetainedBytes(ctx, rig.spec)
		if err != nil {
			t.Fatal(err)
		}
		t.Logf("PERF sync paused t=%ds changes_while_paused=%d retained_wal=%.1fMiB", elapsed+30, p.committed-first, float64(retained)/(1<<20))
	}
	retained, _ := rig.src.RetainedBytes(ctx, rig.spec)
	rig.start()
	deadline := time.Now().Add(2 * time.Minute)
	for rig.applier.Stats().Applied < uint64(p.committed) && time.Now().Before(deadline) {
		time.Sleep(50 * time.Millisecond)
	}
	time.Sleep(time.Second)
	after, _ := rig.src.RetainedBytes(ctx, rig.spec)
	rig.pause()
	t.Logf("PERF sync paused summary rate=%d/s paused=%ds changes=%d retained_before=%.1fMiB retained_paused=%.1fMiB retained_after_resume=%.1fMiB bytes_per_change=%.0f",
		rate, seconds, p.committed-first, float64(before)/(1<<20), float64(retained)/(1<<20), float64(after)/(1<<20), float64(retained-before)/float64(p.committed-first))
}

func TestIntegrationPerfSyncLargeTransaction(t *testing.T) {
	skipUnlessSyncPerf(t)
	n := perfEnvInt("SYNC_PERF_LARGE_TX", 200000)
	rig := newSyncRig(t)
	writer := rig.srcCfg()
	if _, err := writer.Exec(context.Background(), "INSERT INTO public.items SELECT g, 'ins_'||g||repeat('w', 300), g FROM generate_series(1, $1::int) g", n); err != nil {
		t.Fatal(err)
	}
	sampler := enginetest.StartRSSSampler(t)
	start := time.Now()
	rig.start()
	for rig.applier.Stats().Applied < uint64(n) {
		if time.Since(start) > 10*time.Minute {
			t.Fatalf("applied %d of %d in 10 minutes", rig.applier.Stats().Applied, n)
		}
		time.Sleep(20 * time.Millisecond)
	}
	elapsed := time.Since(start)
	rig.pause()
	baseline, peak := sampler.Stop()
	const digest = "SELECT count(*), md5(string_agg(id||name||qty, ',' ORDER BY id)) FROM public.items"
	var srcCount, dstCount int
	var srcHash, dstHash string
	if err := writer.QueryRow(context.Background(), digest).Scan(&srcCount, &srcHash); err != nil {
		t.Fatal(err)
	}
	if err := rig.dstCfg().QueryRow(context.Background(), digest).Scan(&dstCount, &dstHash); err != nil {
		t.Fatal(err)
	}
	if srcCount != dstCount || srcHash != dstHash {
		t.Fatalf("target differs: source %d rows %s, target %d rows %s", srcCount, srcHash, dstCount, dstHash)
	}
	t.Logf("PERF sync large transaction changes=%d wall=%.1fs rss_growth=%.1fMiB", n, elapsed.Seconds(), peak-baseline)
	if growth := peak - baseline; growth > 35 {
		t.Errorf("core RSS grew %.1f MiB, budget is +30 MiB", growth)
	}
}
