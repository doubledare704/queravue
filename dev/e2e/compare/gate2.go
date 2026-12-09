package main

import (
	"errors"
	"fmt"
	"math/rand"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"sync/atomic"
	"time"
)

const (
	syncPGService    = "postgres-logical"
	syncDB           = "qv_sync_src"
	syncTargetDB     = "qv_sync_tgt"
	syncSeedRows     = 20000
	syncChanges      = 50000
	syncBatch        = 500
	killAfterChanges = 20000
	retainedLimit    = 64 << 20
	probeID          = 1000000
)

const pgSyncSchema = `
CREATE TABLE items (id bigint PRIMARY KEY, label text NOT NULL, qty bigint NOT NULL, note text);
CREATE TABLE scratch (id bigint PRIMARY KEY, v text);
`

const pgSyncHashSQL = `SELECT md5(concat_ws('|',
 (SELECT md5(string_agg(row(id, label, qty, note)::text, E'\n' ORDER BY id)) FROM items),
 (SELECT md5(string_agg(row(id, v)::text, E'\n' ORDER BY id)) FROM scratch)))`

func runSync(e *testEnv) error {
	if err := prepareSyncDatabases(e); err != nil {
		return err
	}
	cfg, shared := filepath.Join(e.root, "cfg"), filepath.Join(e.root, "shared")
	for _, dir := range []string{cfg, shared} {
		if err := os.MkdirAll(dir, 0o700); err != nil {
			return err
		}
	}
	bin := filepath.Join(e.root, "queravued")
	if err := sh(filepath.Join(e.repo, "core"), nil, "go", "build", "-o", bin, "./cmd/queravued"); err != nil {
		return fmt.Errorf("build core: %w", err)
	}
	// The keychain, not the memory store: the agent is killed and must find the passwords again.
	agent := &agentProc{bin: bin, args: []string{"--config-dir", cfg}, env: cleanEnv("QUERAVUE_SECRETS=keychain")}
	defer removeKeychainSecrets(cfg)
	defer agent.stop()
	if err := agent.run("agent", "install", "--mode=process"); err != nil {
		return fmt.Errorf("agent install: %w", err)
	}
	if _, err := agent.start(); err != nil {
		return fmt.Errorf("agent start: %w", err)
	}
	hook, err := newWebhookReceiver()
	if err != nil {
		return err
	}
	defer hook.Close()

	flutterEnv := cleanEnv(
		"QUERAVUE_CONFIG_DIR="+cfg,
		"QV_E2E_DIR="+shared,
		"QV_E2E_WEBHOOK="+hook.URL,
		"QV_CANARY="+e.canary,
	)
	appDir := filepath.Join(e.repo, "app")
	setup := startFlutter(appDir, flutterEnv, "integration_test/sync_exit_setup_test.dart")
	defer setup.kill()
	if err := setup.wait(10 * time.Minute); err != nil {
		return fmt.Errorf("setup: %w", err)
	}

	if err := waitUntil("PostgreSQL initial copy", 3*time.Minute, func() bool { return syncedPG(e) }); err != nil {
		return err
	}
	if n := e.mustPsql(syncPGService, "postgres", slotCountSQL); n != "1" {
		return fmt.Errorf("expected one replication slot for the job, found %s", n)
	}
	if err := waitUntil("MongoDB initial copy", 3*time.Minute, func() bool { return syncedMongo(e) }); err != nil {
		return err
	}
	fmt.Println("initial copy done for PostgreSQL and MongoDB")

	pgScenario := scenario{name: "postgres", agent: agent, canary: e.canary, batch: func(r *rand.Rand, first int, ids *idSpace) error {
		_, err := e.psql(syncPGService, syncDB, pgBatchSQL(r, first, ids, e.canary))
		return err
	}, converged: func() bool { return syncedPG(e) }}
	if err := pgScenario.run(); err != nil {
		return err
	}
	retained := e.mustPsql(syncPGService, "postgres", retainedSQL)
	if n, _ := strconv.Atoi(retained); n >= retainedLimit {
		return fmt.Errorf("retained WAL %s bytes is over the %d byte threshold", retained, retainedLimit)
	}
	for _, table := range []string{"items", "scratch"} {
		if dup := e.mustPsql(syncPGService, syncTargetDB, "SELECT count(*) - count(DISTINCT id) FROM "+table); dup != "0" {
			return fmt.Errorf("target %s has %s duplicate keys", table, dup)
		}
	}
	fmt.Println("postgres: hashes equal after kill -9, retained WAL", retained, "bytes, no duplicate keys")

	mongoScenario := scenario{name: "mongodb", agent: agent, canary: e.canary, batch: func(r *rand.Rand, first int, ids *idSpace) error {
		_, err := e.mongosh(syncDB, mongoBatchJS(r, first, ids, e.canary))
		return err
	}, converged: func() bool { return syncedMongo(e) }}
	if err := mongoScenario.run(); err != nil {
		return err
	}
	fmt.Println("mongodb: hashes equal after kill -9")

	finish := startFlutter(appDir, flutterEnv, "integration_test/sync_exit_finish_test.dart")
	defer finish.kill()
	if err := finish.wait(10 * time.Minute); err != nil {
		return fmt.Errorf("finish: %w", err)
	}
	if err := waitUntil("slot and publication removed with the job", time.Minute, func() bool {
		return e.mustPsql(syncPGService, "postgres", slotCountSQL) == "0" &&
			e.mustPsql(syncPGService, syncDB, "SELECT count(*) FROM pg_publication") == "0"
	}); err != nil {
		return err
	}
	fmt.Println("postgres: slot and publication gone after deleting the job")

	output := setup.out.String() + finish.out.String() + hook.all()
	if err := scanForCanary(e.canary, output, cfg); err != nil {
		return err
	}
	fmt.Println("PASS: Gate 2 (sync survives kill -9 under load, hashes equal, slot cleaned up, canary clean)")
	return nil
}

const (
	slotCountSQL = `SELECT count(*) FROM pg_replication_slots WHERE database = '` + syncDB + `'`
	retainedSQL  = `SELECT coalesce(max(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)), 0)::bigint FROM pg_replication_slots WHERE database = '` + syncDB + `'`
)

func waitUntil(what string, within time.Duration, ok func() bool) error {
	deadline := time.Now().Add(within)
	for time.Now().Before(deadline) {
		if ok() {
			return nil
		}
		time.Sleep(time.Second)
	}
	return fmt.Errorf("timed out waiting for %s", what)
}

func syncedPG(e *testEnv) bool {
	src, err1 := e.psql(syncPGService, syncDB, pgSyncHashSQL)
	dst, err2 := e.psql(syncPGService, syncTargetDB, pgSyncHashSQL)
	return err1 == nil && err2 == nil && src == dst
}

func syncedMongo(e *testEnv) bool {
	src, err1 := e.mongosh(syncDB, mongoHashJS)
	dst, err2 := e.mongosh(syncTargetDB, mongoHashJS)
	return err1 == nil && err2 == nil && src == dst
}

func prepareSyncDatabases(e *testEnv) error {
	e.mustPsql(syncPGService, "postgres", `SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname IN ('`+syncDB+`','`+syncTargetDB+`');
SELECT pg_drop_replication_slot(slot_name) FROM pg_replication_slots WHERE database = '`+syncDB+`';`)
	for _, db := range []string{syncDB, syncTargetDB} {
		e.mustPsql(syncPGService, "postgres", fmt.Sprintf("DROP DATABASE IF EXISTS %[1]s WITH (FORCE); CREATE DATABASE %[1]s;", db))
		e.mustPsql(syncPGService, db, pgSyncSchema)
	}
	e.mustPsql(syncPGService, syncDB, fmt.Sprintf(`
INSERT INTO items SELECT g, CASE WHEN g %% 1000 = 0 THEN '%s-' || g ELSE 'item ' || g END, g %% 10, NULL FROM generate_series(1, %d) g;
INSERT INTO scratch SELECT g, 'seed' FROM generate_series(1, 100) g;`, e.canary, syncSeedRows))
	for _, db := range []string{syncDB, syncTargetDB} {
		e.mustMongo(db, "db.dropDatabase(); db.createCollection('items'); db.createCollection('scratch'); print('ok');")
	}
	e.mustMongo(syncDB, fmt.Sprintf(`
const docs = [];
for (let id = 1; id <= %d; id++) docs.push({_id: id, label: id %% 1000 === 0 ? '%s-' + id : 'item ' + id, qty: id %% 10});
for (let i = 0; i < docs.length; i += 10000) db.items.insertMany(docs.slice(i, i + 10000));
print('ok');`, syncSeedRows, e.canary))
	return nil
}

// idSpace tracks which item ids the load may touch.
type idSpace struct{ next int }

func pgBatchSQL(r *rand.Rand, first int, ids *idSpace, canary string) string {
	var b strings.Builder
	for op := first; op < first+syncBatch; op++ {
		switch x := r.Intn(100); {
		case op == 10000 || op == 30000:
			b.WriteString("TRUNCATE scratch;\n")
		case x < 50:
			fmt.Fprintf(&b, "UPDATE items SET qty = qty + 1, note = '%s' WHERE id = %d;\n", canary, 1+r.Intn(ids.next-1))
		case x < 75:
			fmt.Fprintf(&b, "INSERT INTO items VALUES (%d, 'new %[1]d', 1, NULL);\n", ids.next)
			ids.next++
		case x < 95:
			fmt.Fprintf(&b, "DELETE FROM items WHERE id = %d;\n", 1+r.Intn(ids.next-1))
		default:
			fmt.Fprintf(&b, "INSERT INTO scratch VALUES (%d, 'x') ON CONFLICT DO NOTHING;\n", op)
		}
	}
	return b.String()
}

func mongoBatchJS(r *rand.Rand, first int, ids *idSpace, canary string) string {
	var items, scratch strings.Builder
	for op := first; op < first+syncBatch; op++ {
		switch x := r.Intn(100); {
		case op == 10000 || op == 30000:
			scratch.WriteString("db.scratch.deleteMany({});\n")
		case x < 50:
			fmt.Fprintf(&items, "{updateOne: {filter: {_id: %d}, update: {$inc: {qty: 1}, $set: {note: '%s'}}}},", 1+r.Intn(ids.next-1), canary)
		case x < 75:
			fmt.Fprintf(&items, "{insertOne: {document: {_id: %d, label: 'new %[1]d', qty: 1}}},", ids.next)
			ids.next++
		case x < 95:
			fmt.Fprintf(&items, "{deleteOne: {filter: {_id: %d}}},", 1+r.Intn(ids.next-1))
		default:
			fmt.Fprintf(&scratch, "db.scratch.updateOne({_id: %d}, {$set: {v: 'x'}}, {upsert: true});\n", op)
		}
	}
	return "db.items.bulkWrite([" + items.String() + "]);\n" + scratch.String() + "print('ok');"
}

// scenario drives syncChanges mixed changes, kills the agent with kill -9 part way,
// restarts it and waits for source and target to converge.
type scenario struct {
	name      string
	agent     *agentProc
	canary    string
	batch     func(r *rand.Rand, first int, ids *idSpace) error
	converged func() bool
}

func (s scenario) run() error {
	var done atomic.Int64
	loadErr := make(chan error, 1)
	go func() {
		r, ids := rand.New(rand.NewSource(16)), &idSpace{next: syncSeedRows + 1}
		for first := 0; first < syncChanges; first += syncBatch {
			if err := s.batch(r, first, ids); err != nil {
				loadErr <- fmt.Errorf("%s load: %w", s.name, err)
				return
			}
			done.Add(syncBatch)
		}
		loadErr <- nil
	}()

	killed := false
	var loadDone bool
	for !loadDone {
		select {
		case err := <-loadErr:
			if err != nil {
				return err
			}
			loadDone = true
		case <-time.After(100 * time.Millisecond):
			if !killed && done.Load() >= killAfterChanges {
				pid, err := s.agent.waitRunning(5 * time.Second)
				if err != nil {
					return err
				}
				fmt.Println(s.name, "kill -9 agent pid", pid, "after", done.Load(), "changes")
				if err := s.agent.kill9(pid); err != nil {
					return err
				}
				time.Sleep(3 * time.Second)
				newPid, err := s.agent.start()
				if err != nil {
					return fmt.Errorf("restart agent: %w", err)
				}
				if newPid == pid {
					return errors.New("agent pid did not change after kill -9")
				}
				killed = true
			}
		}
	}
	if !killed {
		return fmt.Errorf("%s: the load finished before the agent could be killed", s.name)
	}
	return waitUntil(s.name+" source and target hashes to match", 5*time.Minute, s.converged)
}
