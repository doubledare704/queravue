//go:build integration

package synctunnel_test

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"

	"github.com/doubledare704/queravue/core/internal/changesource"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/syncmongo"
)

func sortedDocs(ctx context.Context, t *testing.T, c *mongo.Collection) []byte {
	t.Helper()
	cur, err := c.Find(ctx, bson.M{}, options.Find().SetSort(bson.M{"_id": 1}))
	if err != nil {
		t.Fatal(err)
	}
	var docs []bson.Raw
	if err = cur.All(ctx, &docs); err != nil {
		t.Fatal(err)
	}
	var all []byte
	for _, d := range docs {
		all = append(all, d...)
	}
	return all
}

func TestMongoChangeStreamThroughSSHTunnel(t *testing.T) {
	stack := startStack(t)
	ctx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()
	admin, err := mongo.Connect(options.Client().ApplyURI(fmt.Sprintf("mongodb://127.0.0.1:%d/?directConnection=true", stack.mongo)))
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = admin.Disconnect(context.Background()) }()
	items, copies := admin.Database("tunnel_src").Collection("items"), admin.Database("tunnel_dst").Collection("items")
	var seed []any
	for i := 1; i <= 200; i++ {
		seed = append(seed, bson.M{"_id": i, "value": fmt.Sprintf("initial %d", i)})
	}
	if _, err = items.InsertMany(ctx, seed); err != nil {
		t.Fatal(err)
	}

	svc := stack.services(t)
	mongoParams := func(db string) map[string]string {
		return map[string]string{"hosts": "mongo:27017", "replica_set": "rs0", "database": db}
	}
	sourceID := stack.addTunneled(t, svc, "mongodb", "tunnelled mongo source", mongoParams("tunnel_src"), "")
	targetID := stack.addTunneled(t, svc, "mongodb", "tunnelled mongo target", mongoParams("tunnel_dst"), "")
	spec := &v1.SyncSpec{
		SourceConnectionId: sourceID, TargetConnectionId: targetID, ReplayDeletes: true,
		InitialCopy: v1.InitialCopyMode_INITIAL_COPY_MODE_RECONCILE,
		Tables:      []*v1.TablePair{{Source: &v1.TableRef{Table: "items"}}},
	}
	session, err := syncmongo.Open(ctx, svc, spec)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = session.Close(ctx) }()
	report, err := session.Preflight(ctx, session.Spec)
	if err != nil {
		t.Fatal(err)
	}
	for _, check := range report.Checks {
		if check.Failed {
			t.Fatalf("preflight %s failed: %s", check.Name, check.Message)
		}
	}
	snapshot, err := session.Snapshot(ctx, session.Spec)
	if err != nil {
		t.Fatal(err)
	}
	if n, err := session.Copy(ctx, snapshot); n != 200 || err != nil {
		t.Fatalf("copy rows = %d, err = %v", n, err)
	}

	var changes []any
	for i := 201; i <= 500; i++ {
		changes = append(changes, bson.M{"_id": i, "value": fmt.Sprintf("streamed %d", i)})
	}
	if _, err = items.InsertMany(ctx, changes); err != nil {
		t.Fatal(err)
	}
	if _, err = items.UpdateMany(ctx, bson.M{"_id": bson.M{"$lte": 50}}, bson.M{"$set": bson.M{"value": "updated"}}); err != nil {
		t.Fatal(err)
	}
	if _, err = items.DeleteMany(ctx, bson.M{"_id": bson.M{"$gt": 190, "$lte": 200}}); err != nil {
		t.Fatal(err)
	}

	const expectedEvents = 300 + 50 + 10
	finished := errors.New("replayed every change")
	var events uint64
	err = session.Stream(ctx, session.Spec, snapshot.Start, func(tx changesource.Transaction) error {
		n, _, err := session.Apply(ctx, tx)
		events += n
		if err == nil && events >= expectedEvents {
			return finished
		}
		return err
	})
	if !errors.Is(err, finished) {
		t.Fatalf("stream ended with %v after %d events", err, events)
	}
	if !bytes.Equal(sortedDocs(ctx, t, items), sortedDocs(ctx, t, copies)) {
		t.Fatal("source and target documents differ after the change stream replay")
	}
}
