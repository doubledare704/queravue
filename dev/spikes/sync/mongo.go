package main

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

func mongoClient(ctx context.Context, port string) *mongo.Client {
	c, err := mongo.Connect(options.Client().ApplyURI("mongodb://127.0.0.1:" + port + "/?directConnection=true"))
	must(err)
	must(c.Ping(ctx, nil))
	return c
}

func collect(ctx context.Context, cs *mongo.ChangeStream, idle time.Duration) []bson.M {
	var out []bson.M
	last := time.Now()
	for time.Since(last) < idle {
		if cs.TryNext(ctx) {
			var ev bson.M
			must(cs.Decode(&ev))
			out = append(out, ev)
			last = time.Now()
			continue
		}
		if cs.Err() != nil {
			out = append(out, bson.M{"operationType": "ERROR:" + cs.Err().Error()})
			break
		}
		time.Sleep(30 * time.Millisecond)
	}
	return out
}

func opCounts(evs []bson.M) map[string]int {
	m := map[string]int{}
	for _, e := range evs {
		m[fmt.Sprint(e["operationType"])]++
	}
	return m
}

func mongoSpike(port, otherPort string) {
	ctx := context.Background()
	c := mongoClient(ctx, port)
	defer c.Disconnect(ctx)
	db := c.Database("s1")
	must(db.Drop(ctx))
	coll := db.Collection("docs")

	var hello bson.M
	must(db.RunCommand(ctx, bson.D{{Key: "hello", Value: 1}}).Decode(&hello))
	_, hasCT := hello["$clusterTime"]
	result("replica set: setName=%v clusterTime present=%v", hello["setName"], hasCT)

	_, err := coll.InsertMany(ctx, []any{bson.M{"_id": 1, "v": "seed"}})
	must(err)
	cs, err := coll.Watch(ctx, mongo.Pipeline{}, options.ChangeStream().SetFullDocument(options.UpdateLookup))
	must(err)
	cs.TryNext(ctx)
	tokenBefore := cs.ResumeToken()
	result("resume token available before any event (post-batch token from TryNext): %v", tokenBefore != nil)
	cs.Close(ctx)

	many := make([]any, 0, 1000)
	for i := 2; i <= 1001; i++ {
		many = append(many, bson.M{"_id": i, "v": "during-copy", "pad": strings.Repeat("x", 200)})
	}
	_, err = coll.InsertMany(ctx, many)
	must(err)

	cs2, err := coll.Watch(ctx, mongo.Pipeline{}, options.ChangeStream().SetFullDocument(options.UpdateLookup).SetResumeAfter(tokenBefore))
	must(err)
	evs := collect(ctx, cs2, 1500*time.Millisecond)
	result("resume from pre-copy token: events=%d (expect 1000 inserts, none for the seed row before the token): %v", len(evs), opCounts(evs))
	cs2.Close(ctx)

	cs3, err := coll.Watch(ctx, mongo.Pipeline{}, options.ChangeStream().SetFullDocument(options.UpdateLookup))
	must(err)
	cs3.TryNext(ctx)
	_, err = coll.UpdateOne(ctx, bson.M{"_id": 5}, bson.M{"$set": bson.M{"v": "u1"}})
	must(err)
	_, err = coll.UpdateOne(ctx, bson.M{"_id": 6}, bson.M{"$set": bson.M{"v": "u2"}})
	must(err)
	_, err = coll.DeleteOne(ctx, bson.M{"_id": 6})
	must(err)
	_, err = coll.ReplaceOne(ctx, bson.M{"_id": 7}, bson.M{"v": "replaced"})
	must(err)
	_, err = coll.DeleteOne(ctx, bson.M{"_id": 8})
	must(err)
	evs = collect(ctx, cs3, 1500*time.Millisecond)
	result("update/delete/replace events: %v", opCounts(evs))
	for _, e := range evs {
		op := fmt.Sprint(e["operationType"])
		key := e["documentKey"]
		_, hasFull := e["fullDocument"]
		full := e["fullDocument"]
		if op == "update" || op == "replace" || op == "delete" {
			result("  %s key=%v fullDocument present=%v value=%v", op, key, hasFull && full != nil, full)
		}
	}
	cs3.Close(ctx)

	mdb := c.Database("s1")
	cs4, err := mdb.Watch(ctx, mongo.Pipeline{}, options.ChangeStream().SetFullDocument(options.UpdateLookup).SetShowExpandedEvents(true))
	must(err)
	cs4.TryNext(ctx)
	must(mdb.CreateCollection(ctx, "second"))
	_, err = mdb.Collection("second").InsertOne(ctx, bson.M{"_id": 1})
	must(err)
	must(mdb.Collection("second").Drop(ctx))
	evs = collect(ctx, cs4, 1500*time.Millisecond)
	var seq []string
	for _, e := range evs {
		seq = append(seq, fmt.Sprint(e["operationType"]))
	}
	result("database-level stream across create, insert, drop: %v", seq)
	cs4.Close(ctx)

	cs5, err := coll.Watch(ctx, mongo.Pipeline{}, options.ChangeStream().SetFullDocument(options.UpdateLookup))
	must(err)
	cs5.TryNext(ctx)
	must(c.Database("admin").RunCommand(ctx, bson.D{{Key: "renameCollection", Value: "s1.docs"}, {Key: "to", Value: "s1.docs2"}}).Err())
	evs = collect(ctx, cs5, 1500*time.Millisecond)
	var seq2 []string
	for _, e := range evs {
		seq2 = append(seq2, fmt.Sprint(e["operationType"]))
	}
	result("collection stream after rename: %v", seq2)
	var tokenAfterInvalidate bson.Raw
	if len(evs) > 0 {
		tokenAfterInvalidate = cs5.ResumeToken()
	}
	_ = tokenAfterInvalidate
	cs5.Close(ctx)

	coll2 := db.Collection("docs2")
	cs6, err := coll2.Watch(ctx, mongo.Pipeline{}, options.ChangeStream().SetFullDocument(options.UpdateLookup))
	must(err)
	cs6.TryNext(ctx)
	must(coll2.Drop(ctx))
	evs = collect(ctx, cs6, 1500*time.Millisecond)
	var seq3 []string
	for _, e := range evs {
		seq3 = append(seq3, fmt.Sprint(e["operationType"]))
	}
	result("collection stream after drop: %v; stream error=%v", seq3, errString(cs6.Err()))
	cs6.Close(ctx)

	other := mongoClient(ctx, otherPort)
	defer other.Disconnect(ctx)
	must(other.Database("s1").Drop(ctx))
	ocoll := other.Database("s1").Collection("docs")
	_, err = ocoll.InsertOne(ctx, bson.M{"_id": 1})
	must(err)
	cs7, err := ocoll.Watch(ctx, mongo.Pipeline{})
	must(err)
	cs7.TryNext(ctx)
	_, err = ocoll.InsertOne(ctx, bson.M{"_id": 2})
	must(err)
	collect(ctx, cs7, 800*time.Millisecond)
	foreign := cs7.ResumeToken()
	cs7.Close(ctx)

	cs8, err := db.Collection("t8").Watch(ctx, mongo.Pipeline{}, options.ChangeStream().SetResumeAfter(foreign))
	if err == nil {
		collect(ctx, cs8, 2*time.Second)
		err = cs8.Err()
		cs8.Close(ctx)
	}
	result("resume with a token the oplog does not contain (token from another cluster): %s", errDetail(err))

	cs8b, err := db.Collection("t8").Watch(ctx, mongo.Pipeline{}, options.ChangeStream().SetStartAtOperationTime(&bson.Timestamp{T: 1, I: 1}))
	if err == nil {
		collect(ctx, cs8b, 2*time.Second)
		err = cs8b.Err()
		cs8b.Close(ctx)
	}
	result("start at an operation time older than the oplog (stands in for a rolled-over oplog): %s", errDetail(err))

	txColl := db.Collection("tx")
	cs9, err := txColl.Watch(ctx, mongo.Pipeline{}, options.ChangeStream())
	must(err)
	cs9.TryNext(ctx)
	sess, err := c.StartSession()
	must(err)
	_, err = sess.WithTransaction(ctx, func(sc context.Context) (any, error) {
		for i := 1; i <= 3; i++ {
			if _, err := txColl.InsertOne(sc, bson.M{"_id": i}); err != nil {
				return nil, err
			}
		}
		return nil, nil
	})
	must(err)
	evs = collect(ctx, cs9, 1500*time.Millisecond)
	var cts []string
	for _, e := range evs {
		cts = append(cts, fmt.Sprint(e["clusterTime"]))
	}
	result("multi-document transaction: %d events, distinct clusterTime values=%d (events from one commit share a clusterTime and arrive together)", len(evs), len(uniq(cts)))
	cs9.Close(ctx)

	big := db.Collection("big")
	cs10, err := big.Watch(ctx, mongo.Pipeline{}, options.ChangeStream().SetFullDocument(options.UpdateLookup).SetBatchSize(1000))
	must(err)
	cs10.TryNext(ctx)
	docs := make([]any, 0, 1000)
	for b := 0; b < 100; b++ {
		docs = docs[:0]
		for i := 0; i < 1000; i++ {
			docs = append(docs, bson.M{"b": b, "i": i, "pad": strings.Repeat("y", 100)})
		}
		_, err = big.InsertMany(ctx, docs)
		must(err)
	}
	t0 := time.Now()
	n := 0
	deadline := time.Now().Add(60 * time.Second)
	for n < 100000 && time.Now().Before(deadline) {
		if cs10.TryNext(ctx) {
			var ev bson.Raw
			must(cs10.Decode(&ev))
			n++
		} else if cs10.Err() != nil {
			break
		} else {
			time.Sleep(5 * time.Millisecond)
		}
	}
	el := time.Since(t0)
	result("change stream throughput, 100000 inserts after the fact: %d events in %s (%.0f events/s, decode into bson.Raw only)", n, el.Round(time.Millisecond), float64(n)/el.Seconds())
	cs10.Close(ctx)
}

func errDetail(err error) string {
	if err == nil {
		return "no error"
	}
	var ce mongo.CommandError
	if errors.As(err, &ce) {
		return fmt.Sprintf("code=%d name=%s labels=%v message=%s", ce.Code, ce.Name, ce.Labels, ce.Message)
	}
	return errString(err)
}

func errString(err error) string {
	if err == nil {
		return "none"
	}
	return strings.ReplaceAll(err.Error(), "\n", " ")
}

func uniq(in []string) map[string]bool {
	m := map[string]bool{}
	for _, s := range in {
		m[s] = true
	}
	return m
}

func mongoLostSpike(port string) {
	ctx := context.Background()
	c := mongoClient(ctx, port)
	defer c.Disconnect(ctx)
	db := c.Database("s1lost")
	must(db.Drop(ctx))
	coll := db.Collection("docs")
	cs, err := coll.Watch(ctx, mongo.Pipeline{}, options.ChangeStream())
	must(err)
	cs.TryNext(ctx)
	_, err = coll.InsertOne(ctx, bson.M{"_id": 1})
	must(err)
	evs := collect(ctx, cs, 800*time.Millisecond)
	token := cs.ResumeToken()
	cs.Close(ctx)
	tokenTime := evs[0]["clusterTime"].(bson.Timestamp)

	pad := strings.Repeat("z", 200000)
	other := db.Collection("filler")
	var first bson.M
	inserted := 0
	for inserted < 4000 {
		for i := 0; i < 100; i++ {
			_, err = other.InsertOne(ctx, bson.M{"i": inserted, "pad": pad})
			must(err)
			inserted++
		}
		first = bson.M{}
		must(c.Database("local").Collection("oplog.rs").FindOne(ctx, bson.M{}, options.FindOne().SetSort(bson.M{"$natural": 1})).Decode(&first))
		ft := first["ts"].(bson.Timestamp)
		if ft.T > tokenTime.T || (ft.T == tokenTime.T && ft.I > tokenTime.I) {
			break
		}
	}
	result("oplog rolled after %d filler documents (200 KB each): first oplog entry ts=%v is newer than the token's event time %v", inserted, first["ts"], tokenTime)

	cs2, err := coll.Watch(ctx, mongo.Pipeline{}, options.ChangeStream().SetResumeAfter(token))
	if err == nil {
		collect(ctx, cs2, 1500*time.Millisecond)
		err = cs2.Err()
		cs2.Close(ctx)
	}
	result("resume after the oplog rolled over: %s", errDetail(err))
}
