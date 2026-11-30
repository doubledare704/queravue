package main

import (
	"context"
	"fmt"
	"net"
	"strings"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
)

const (
	mongoDatabase  = "workload"
	profilerSlowMs = 100
	insertBatch    = 10_000
)

type mongoRunner struct {
	client *mongo.Client
	db     *mongo.Database
}

func openMongo(ctx context.Context) (runner, error) {
	uri := "mongodb://" + net.JoinHostPort(env("MONGO_HOST", "127.0.0.1"), env("MONGO_PORT", "27017")) + "/?directConnection=true"
	client, err := mongo.Connect(options.Client().ApplyURI(uri))
	if err != nil {
		return nil, err
	}
	if err := client.Ping(ctx, nil); err != nil {
		return nil, fmt.Errorf("mongo: %w (is `make db-up` running?)", err)
	}
	return &mongoRunner{client: client, db: client.Database(mongoDatabase)}, nil
}

func (r *mongoRunner) close() { _ = r.client.Disconnect(context.Background()) }

func (r *mongoRunner) setup(ctx context.Context, rows int, resetStats bool) error {
	events := r.db.Collection("events")
	if n, err := events.EstimatedDocumentCount(ctx); err != nil || int(n) != rows {
		if err := r.db.Drop(ctx); err != nil {
			return err
		}
		for start := 1; start <= rows; start += insertBatch {
			batch := make([]any, 0, insertBatch)
			for g := start; g < start+insertBatch && g <= rows; g++ {
				batch = append(batch, bson.D{{Key: "_id", Value: g}, {Key: "user_id", Value: 1 + g%1000},
					{Key: "kind", Value: fmt.Sprintf("k%d", g%8)}, {Key: "payload", Value: fmt.Sprintf("%032x", g*2654435761)}})
			}
			if _, err := events.InsertMany(ctx, batch); err != nil {
				return err
			}
		}
		regions := make([]any, 0, 20)
		for g := 1; g <= 20; g++ {
			regions = append(regions, bson.D{{Key: "_id", Value: g}, {Key: "id", Value: g}})
		}
		if _, err := r.db.Collection("regions").InsertMany(ctx, regions); err != nil {
			return err
		}
	}
	if resetStats {
		if err := r.db.RunCommand(ctx, bson.D{{Key: "profile", Value: 0}}).Err(); err != nil {
			return err
		}
		_ = r.db.Collection("system.profile").Drop(ctx)
	}
	return r.db.RunCommand(ctx, bson.D{{Key: "profile", Value: 1}, {Key: "slowms", Value: profilerSlowMs}}).Err()
}

func (r *mongoRunner) cheap(ctx context.Context, n int) error {
	switch n % 3 {
	case 0:
		return r.db.Collection("events").FindOne(ctx, bson.D{{Key: "_id", Value: 1 + n%900}}).Err()
	case 1:
		return r.db.Collection("regions").FindOne(ctx, bson.D{{Key: "_id", Value: 1 + n%20}}).Err()
	}
	_, err := r.db.Collection("regions").CountDocuments(ctx, bson.D{})
	return err
}

func (r *mongoRunner) planted(ctx context.Context, _ string, q plantedQuery) error {
	var command bson.D
	if err := bson.UnmarshalExtJSON(q.Body, false, &command); err != nil {
		return err
	}
	var result struct {
		Cursor struct {
			ID         int64  `bson:"id"`
			Collection string `bson:"ns"`
		}
	}
	if err := r.db.RunCommand(ctx, command).Decode(&result); err != nil {
		return err
	}
	if result.Cursor.ID == 0 {
		return nil
	}
	_, collection, _ := strings.Cut(result.Cursor.Collection, ".")
	return r.db.RunCommand(ctx, bson.D{{Key: "killCursors", Value: collection}, {Key: "cursors", Value: bson.A{result.Cursor.ID}}}).Err()
}
