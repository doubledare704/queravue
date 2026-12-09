//go:build integration

package tasks_test

import (
	"context"
	"crypto/sha256"
	"fmt"
	"strings"
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	mongoengine "github.com/doubledare704/queravue/core/internal/engine/mongo"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
	"github.com/doubledare704/queravue/core/internal/tasks"
)

func TestIntegrationMongoSyncOplogRollover(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 12*time.Minute)
	defer cancel()
	host := startDisposableReplicaSet(t, ctx)
	client, err := mongo.Connect(options.Client().ApplyURI("mongodb://" + host + "/?replicaSet=rs0&directConnection=true"))
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = client.Disconnect(context.Background()) }()
	suffix := time.Now().UnixNano()
	srcName, dstName, fillerName := fmt.Sprintf("qv_roll_src_%d", suffix), fmt.Sprintf("qv_roll_dst_%d", suffix), fmt.Sprintf("qv_roll_fill_%d", suffix)
	src, dst := client.Database(srcName).Collection("items"), client.Database(dstName).Collection("items")
	if _, err = src.InsertMany(ctx, []any{bson.M{"_id": 1, "value": "one"}, bson.M{"_id": 2, "value": "two"}}); err != nil {
		t.Fatal(err)
	}
	eng := mongoengine.New(mongoengine.VariantMongoDB)
	registry, err := engine.NewRegistry(eng)
	if err != nil {
		t.Fatal(err)
	}
	dir := t.TempDir()
	conns := connections.NewService(registry, connections.NewFileStore(dir), secrets.NewMemory())
	makeConn := func(name, db string) connections.Connection {
		t.Helper()
		c, e := conns.Create(ctx, connections.Connection{Name: name, EngineID: mongoengine.ID, Params: map[string]string{mongoengine.ParamHosts: host, mongoengine.ParamReplicaSet: "rs0", mongoengine.ParamDirect: "true", mongoengine.ParamDatabase: db}}, nil)
		if e != nil {
			t.Fatal(e)
		}
		return c
	}
	source, target := makeConn("scratch source", srcName), makeConn("scratch target", dstName)
	state := t.TempDir()
	mgr, err := tasks.NewManager(tasks.ManagerConfig{ConfigDir: t.TempDir(), StateDir: state, Logger: quietLogger(), Runners: tasks.DefaultRunners(tasks.RunnerDeps{Connections: conns, StateDir: state})})
	if err != nil {
		t.Fatal(err)
	}
	defer mgr.Shutdown(false, 0)
	if err = mgr.Start(ctx); err != nil {
		t.Fatal(err)
	}
	spec := &v1.SyncSpec{SourceConnectionId: source.ID, TargetConnectionId: target.ID, InitialCopy: v1.InitialCopyMode_INITIAL_COPY_MODE_RECONCILE, ReplayDeletes: true, Tables: []*v1.TablePair{{Source: &v1.TableRef{Table: "items"}}}}
	definition := &v1.Job{Name: "rollover", Enabled: true, Kind: v1.JobKind_JOB_KIND_SYNC, Spec: &v1.Job_Sync{Sync: spec}}
	if e := tasks.GateJob(ctx, mgr.Registry, definition, true, time.Now()); e != nil {
		t.Fatal(e)
	}
	job, err := mgr.Jobs.Create(definition, "mongo-rollover")
	if err != nil {
		t.Fatal(err)
	}
	wait := func(label string, check func() bool) {
		t.Helper()
		until := time.Now().Add(30 * time.Second)
		for !check() {
			if time.Now().After(until) {
				runs, _, _ := mgr.Runs.ListRuns(ctx, tasks.RunFilter{JobID: job.GetId(), Limit: 10})
				t.Fatalf("timeout waiting for %s: %+v", label, runs)
			}
			time.Sleep(50 * time.Millisecond)
		}
	}
	mgr.Scheduler.Tick(ctx)
	wait("streaming", func() bool {
		s, e := mgr.SyncStatus(ctx, job.GetId())
		return e == nil && s.GetPhase() == v1.SyncPhase_SYNC_PHASE_STREAMING && s.GetCheckpoint() != ""
	})
	hash := func(c *mongo.Collection) [32]byte {
		t.Helper()
		cur, e := c.Find(ctx, bson.D{}, options.Find().SetSort(bson.D{{Key: "_id", Value: 1}}))
		if e != nil {
			t.Fatal(e)
		}
		defer func() { _ = cur.Close(ctx) }()
		h := sha256.New()
		for cur.Next(ctx) {
			_, _ = h.Write(cur.Current)
		}
		if e = cur.Err(); e != nil {
			t.Fatal(e)
		}
		var sum [32]byte
		copy(sum[:], h.Sum(nil))
		return sum
	}
	before := hash(dst)
	if _, err = mgr.Jobs.Mutate(job.GetId(), func(j *v1.Job) error { j.Enabled = false; return nil }); err != nil {
		t.Fatal(err)
	}
	mgr.Scheduler.Kick()
	wait("pause", func() bool { return mgr.Scheduler.ActiveRuns() == 0 })
	if _, err = src.DeleteOne(ctx, bson.M{"_id": 1}); err != nil {
		t.Fatal(err)
	}
	if _, err = src.UpdateOne(ctx, bson.M{"_id": 2}, bson.M{"$set": bson.M{"value": "updated"}}); err != nil {
		t.Fatal(err)
	}
	if _, err = src.InsertOne(ctx, bson.M{"_id": 3, "value": "three"}); err != nil {
		t.Fatal(err)
	}
	// Capture a physical oplog entry after the checkpoint and wait until it is gone.
	var marker struct {
		TS bson.Timestamp `bson:"ts"`
	}
	if err = client.Database("local").Collection("oplog.rs").FindOne(ctx, bson.D{}, options.FindOne().SetSort(bson.D{{Key: "$natural", Value: -1}})).Decode(&marker); err != nil {
		t.Fatal(err)
	}
	filler := client.Database(fillerName).Collection("noise")
	payload := strings.Repeat("x", 1024*1024)
	const docsPerBatch = 16
	oplog := client.Database("local").Collection("oplog.rs")
	for i := 0; ; i += docsPerBatch {
		if ctx.Err() != nil {
			t.Fatalf("oplog did not roll past marker after %d MiB: %v", i, ctx.Err())
		}
		batch := make([]any, docsPerBatch)
		for j := range batch {
			batch[j] = bson.M{"_id": i + j, "payload": payload}
		}
		if _, err = filler.InsertMany(ctx, batch, options.InsertMany().SetOrdered(false)); err != nil {
			t.Fatal(err)
		}
		var oldest struct {
			TS bson.Timestamp `bson:"ts"`
		}
		if err = oplog.FindOne(ctx, bson.D{}, options.FindOne().SetSort(bson.D{{Key: "$natural", Value: 1}})).Decode(&oldest); err != nil {
			t.Fatal(err)
		}
		if oldest.TS.T > marker.TS.T || (oldest.TS.T == marker.TS.T && oldest.TS.I > marker.TS.I) {
			t.Logf("oplog rolled after %d MiB", i+docsPerBatch)
			break
		}
		// Truncation waits for a storage checkpoint (about 60 s), so the oplog rolls late; drop the data to bound disk use.
		if (i+docsPerBatch)%256 == 0 {
			if err = filler.Drop(ctx); err != nil {
				t.Fatal(err)
			}
		}
		time.Sleep(20 * time.Millisecond)
	}
	if _, err = mgr.Jobs.Mutate(job.GetId(), func(j *v1.Job) error { j.Enabled = true; return nil }); err != nil {
		t.Fatal(err)
	}
	mgr.Scheduler.Tick(ctx)
	wait("needs attention", func() bool {
		s, e := mgr.SyncStatus(ctx, job.GetId())
		return e == nil && s.GetPhase() == v1.SyncPhase_SYNC_PHASE_NEEDS_ATTENTION
	})
	status, err := mgr.SyncStatus(ctx, job.GetId())
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(status.GetError().GetMessage(), "re-copy required") {
		t.Fatalf("status: %v", status)
	}
	runs, _, err := mgr.Runs.ListRuns(ctx, tasks.RunFilter{JobID: job.GetId(), Limit: 10})
	if err != nil {
		t.Fatal(err)
	}
	if len(runs) == 0 || runs[0].Status != tasks.StatusNeedsAttention || runs[0].Reason != "recopy_required" {
		t.Fatalf("runs: %+v", runs)
	}
	if n, e := dst.CountDocuments(ctx, bson.M{"_id": 1, "value": "one"}); e != nil || n != 1 {
		t.Fatalf("target changed after lost token: %d %v", n, e)
	}
	if n, e := dst.CountDocuments(ctx, bson.M{}); e != nil || n != 2 {
		t.Fatalf("target count after lost token: %d %v", n, e)
	}
	if after := hash(dst); before != after {
		t.Fatalf("target changed after lost token: %x != %x", before, after)
	}
	if err = mgr.DropSyncSlot(ctx, job.GetId()); err != nil {
		t.Fatal(err)
	}
	if _, err = mgr.Jobs.Mutate(job.GetId(), func(j *v1.Job) error { j.Enabled = true; return nil }); err != nil {
		t.Fatal(err)
	}
	mgr.Scheduler.Tick(ctx)
	wait("re-copy", func() bool {
		s, e := mgr.SyncStatus(ctx, job.GetId())
		return e == nil && s.GetPhase() == v1.SyncPhase_SYNC_PHASE_STREAMING
	})

	if a, b := hash(src), hash(dst); a != b {
		t.Fatalf("hash mismatch after re-copy: %x != %x", a, b)
	}
	if _, err = src.UpdateOne(ctx, bson.M{"_id": 2}, bson.M{"$set": bson.M{"value": "streamed"}}); err != nil {
		t.Fatal(err)
	}
	wait("post-recopy replay", func() bool { return hash(src) == hash(dst) })

}
