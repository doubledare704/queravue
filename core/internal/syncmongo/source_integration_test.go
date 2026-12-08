//go:build integration

package syncmongo

import (
	"context"
	"errors"
	"fmt"
	"os"
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"

	"github.com/doubledare704/queravue/core/internal/changesource"
	v1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestIntegrationMongoCopyResumeAndCollectionDrop(t *testing.T) {
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	uri := os.Getenv("QV_SYNC_MONGO_URI")
	if uri == "" {
		uri = "mongodb://127.0.0.1:27017/?replicaSet=rs0&directConnection=true"
	}
	client, err := mongo.Connect(options.Client().ApplyURI(uri))
	if err != nil {
		t.Fatal("could not configure scratch MongoDB")
	}
	suffix := time.Now().UnixNano()
	src, dst := fmt.Sprintf("qv_sync_src_%d", suffix), fmt.Sprintf("qv_sync_dst_%d", suffix)
	originals, replicas := client.Database(src).Collection("items"), client.Database(dst).Collection("items")
	defer func() {
		cleanup, stop := context.WithTimeout(context.Background(), 5*time.Second)
		defer stop()
		_ = client.Database(src).Drop(cleanup)
		_ = client.Database(dst).Drop(cleanup)
		_ = client.Disconnect(cleanup)
	}()
	spec := &v1.SyncSpec{
		ReplayDeletes: true,
		InitialCopy:   v1.InitialCopyMode_INITIAL_COPY_MODE_RECONCILE,
		Tables:        []*v1.TablePair{{Source: &v1.TableRef{Table: "items"}}},
	}
	session, err := newSession(endpoint{client: client, defaultDB: src, close: func() {}}, endpoint{client: client, defaultDB: dst, close: func() {}}, spec)
	if err != nil {
		t.Fatal(err)
	}
	if _, err = originals.InsertMany(ctx, []any{bson.M{"_id": 1, "value": "one"}, bson.M{"_id": 2, "value": "two"}}); err != nil {
		t.Fatal(err)
	}
	if _, err = replicas.InsertOne(ctx, bson.M{"_id": 99}); err != nil {
		t.Fatal(err)
	}
	report, err := session.Preflight(ctx, session.Spec)
	if err != nil {
		t.Fatal(err)
	}
	for _, check := range report.Checks {
		if check.Failed {
			t.Fatalf("preflight failed: %s", check.Message)
		}
	}
	snapshot, err := session.Snapshot(ctx, session.Spec)
	if err != nil {
		t.Fatal(err)
	}
	if n, err := session.Copy(ctx, snapshot); n != 2 || err != nil {
		t.Fatalf("copy rows=%d, err=%v", n, err)
	}
	if err := replicas.FindOne(ctx, bson.M{"_id": 99}).Err(); !errors.Is(err, mongo.ErrNoDocuments) {
		t.Fatalf("reconcile left a target-only document: %v", err)
	}
	if _, err = originals.DeleteOne(ctx, bson.M{"_id": 1}); err != nil {
		t.Fatal(err)
	}
	if _, err = originals.UpdateOne(ctx, bson.M{"_id": 2}, bson.M{"$set": bson.M{"value": "changed"}}); err != nil {
		t.Fatal(err)
	}
	if _, err = originals.InsertOne(ctx, bson.M{"_id": 3, "value": "three"}); err != nil {
		t.Fatal(err)
	}
	finished := errors.New("stop after replay")
	cp := snapshot.Start
	for range 2 {
		var applied uint64
		err = session.Stream(ctx, session.Spec, snapshot.Start, func(tx changesource.Transaction) error {
			n, _, err := session.Apply(ctx, tx)
			if err != nil {
				return err
			}
			applied += n
			if applied == 3 && tx.End != "" {
				cp = tx.End
				return finished
			}
			return nil
		})
		if !errors.Is(err, finished) {
			t.Fatal(err)
		}
	}
	if n, err := replicas.CountDocuments(ctx, bson.M{}); n != 2 || err != nil {
		t.Fatalf("target count=%d, err=%v", n, err)
	}
	if err = replicas.FindOne(ctx, bson.M{"_id": 2, "value": "changed"}).Err(); err != nil {
		t.Fatal(err)
	}
	if err = originals.Drop(ctx); err != nil {
		t.Fatal(err)
	}
	if err = session.Stream(ctx, session.Spec, cp, func(changesource.Transaction) error { return nil }); !errors.Is(err, changesource.ErrSchemaDrift) {
		t.Fatalf("drop returned %v", err)
	}
	if _, err = originals.InsertOne(ctx, bson.M{"_id": 4}); err != nil {
		t.Fatal(err)
	}
	snapshot, err = session.Snapshot(ctx, session.Spec)
	if err != nil {
		t.Fatal(err)
	}
	err = client.Database("admin").RunCommand(ctx, bson.D{{Key: "renameCollection", Value: src + ".items"}, {Key: "to", Value: src + ".renamed"}}).Err()
	if err != nil {
		t.Fatal(err)
	}
	if err = session.Stream(ctx, session.Spec, snapshot.Start, func(changesource.Transaction) error { return nil }); !errors.Is(err, changesource.ErrSchemaDrift) {
		t.Fatalf("rename returned %v", err)
	}
}
