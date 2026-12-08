// Package syncmongo copies and replicates BSON documents between MongoDB replica sets.
package syncmongo

import (
	"cmp"
	"context"
	"fmt"

	"slices"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"
	"go.mongodb.org/mongo-driver/v2/mongo/readconcern"
	"go.mongodb.org/mongo-driver/v2/mongo/readpref"
	"go.mongodb.org/mongo-driver/v2/mongo/writeconcern"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/syncpg"
)

func (p collectionPair) model(c changesource.Change) (mongo.WriteModel, int, error) {
	id, ok := c.Key["_id"]
	if !ok {
		return nil, 0, changesource.ErrSchemaDrift
	}
	filter := bson.D{{Key: "_id", Value: id}}
	if c.Op == changesource.OpDelete {
		return mongo.NewDeleteOneModel().SetFilter(filter), documentSize(id), nil
	}
	doc := bson.M{}
	size := 0
	for k, v := range c.Row {
		if slices.Contains(p.spec.GetIgnoredColumns(), k) {
			continue
		}
		dst := cmp.Or(p.spec.GetColumnMap()[k], k)
		if _, exists := doc[dst]; exists || slices.Contains(p.spec.GetIgnoredTargetColumns(), dst) {
			return nil, 0, changesource.ErrSchemaDrift
		}
		doc[dst] = v
		size += len(dst) + documentSize(v)
	}
	if _, ok := doc["_id"]; !ok {
		return nil, 0, changesource.ErrSchemaDrift
	}
	if len(p.spec.GetIgnoredTargetColumns()) == 0 {
		return mongo.NewReplaceOneModel().SetFilter(filter).SetReplacement(doc).SetUpsert(true), size, nil
	}
	// Preserve target-only fields while removing source fields that disappeared.
	keep := bson.M{"$filter": bson.M{"input": bson.M{"$objectToArray": "$$ROOT"}, "as": "field", "cond": bson.M{"$in": bson.A{"$$field.k", bson.M{"$literal": p.spec.GetIgnoredTargetColumns()}}}}}
	update := mongo.Pipeline{bson.D{{Key: "$replaceWith", Value: bson.M{"$mergeObjects": bson.A{bson.M{"$arrayToObject": keep}, bson.M{"$literal": doc}}}}}}
	return mongo.NewUpdateOneModel().SetFilter(filter).SetUpdate(update).SetUpsert(true), size, nil
}

func documentSize(v any) int {
	if raw, ok := v.(bson.RawValue); ok {
		return len(raw.Value) + 1
	}
	return 0
}

// Apply commits ordered writes before the runner advances the checkpoint.
func (s *Session) Apply(ctx context.Context, tx changesource.Transaction) (uint64, uint64, error) {
	if len(tx.Changes) == 0 {
		return 0, 0, nil
	}
	session, err := s.target.StartSession()
	if err != nil {
		return 0, 0, safeError(err)
	}
	defer func() {
		c, cancel := context.WithTimeout(context.WithoutCancel(ctx), 3*time.Second)
		defer cancel()
		session.EndSession(c)
	}()
	var n, skipped uint64
	for i := 0; i < len(tx.Changes); {
		end := i
		size := 0
		var groups []bulkGroup
		for end < len(tx.Changes) && end-i < maxChanges {
			c := tx.Changes[end]
			p, ok := s.pairs[c.Table]
			if !ok {
				return n, skipped, changesource.ErrSchemaDrift
			}
			if c.Op == changesource.OpDelete && !s.replayDeletes {
				skipped++
				end++
				continue
			}
			m, bytes, err := p.model(c)
			if err != nil {
				return n, skipped, err
			}
			if end > i && size+bytes > maxBatchBytes {
				break
			}
			size += bytes
			if len(groups) == 0 || groups[len(groups)-1].target != p.target {
				groups = append(groups, bulkGroup{target: p.target})
			}
			g := &groups[len(groups)-1]
			g.models = append(g.models, m)
			end++
		}
		if len(groups) > 0 {
			_, err := session.WithTransaction(ctx, func(ctx context.Context) (any, error) {
				for _, g := range groups {
					_, err := s.target.Database(g.target.Schema).Collection(g.target.Name).BulkWrite(ctx, g.models)
					if err != nil {
						return nil, fmt.Errorf("mongo sync: apply ordered bulk write: %w", err)
					}
				}
				return nil, nil
			}, options.Transaction().SetWriteConcern(writeconcern.Majority()))
			if err != nil {
				return n, skipped, s.writeError(err)
			}
			for _, g := range groups {
				n += uint64(len(g.models))
			}
		}
		i = end
	}
	return n, skipped, nil
}

type bulkGroup struct {
	target changesource.Table
	models []mongo.WriteModel
}

func (s *Session) writeError(err error) error {
	if !s.replayDeletes && mongo.IsDuplicateKeyError(err) {
		return &syncpg.NeedsAttentionError{Code: syncpg.CodeUniqueViolationReplayOff, Message: "a target unique key conflicts while deletes are skipped", Hint: "Turn on replay deletes, or run a data diff with deletes."}
	}
	return safeError(err)
}

// Copy streams the initial contents in bounded batches.
func (s *Session) Copy(ctx context.Context, _ changesource.Snapshot) (uint64, error) {
	var copied uint64
	for _, src := range s.Spec.Tables {
		p := s.pairs[src]
		cursor, err := s.sourceDatabase(src.Schema).Collection(src.Name).Find(ctx, bson.D{}, options.Find().SetBatchSize(128).SetSort(bson.D{{Key: "_id", Value: 1}}))
		if err != nil {
			return copied, safeError(err)
		}
		n, err := s.copyCursor(ctx, src, cursor)
		closeCursor(ctx, cursor)
		copied += n
		if err != nil {
			return copied, err
		}
		if s.reconcile && s.replayDeletes {
			if err := s.deleteUnmatched(ctx, src, p.target); err != nil {
				return copied, err
			}
		}
	}
	return copied, nil
}

func (s *Session) copyCursor(ctx context.Context, src changesource.Table, cursor *mongo.Cursor) (uint64, error) {
	var copied uint64
	var tx changesource.Transaction
	size := 0
	flush := func() error {
		n, _, err := s.Apply(ctx, tx)
		copied += n
		tx = changesource.Transaction{}
		size = 0
		return err
	}
	for cursor.Next(ctx) {
		if len(tx.Changes) >= maxChanges || size+len(cursor.Current) > maxBatchBytes {
			if err := flush(); err != nil {
				return copied, err
			}
		}
		// The driver reuses the cursor batch after getMore.
		row, err := rawFields(slices.Clone(cursor.Current))
		if err != nil {
			return copied, err
		}
		tx.Changes = append(tx.Changes, changesource.Change{Op: changesource.OpInsert, Table: src, Row: row, Key: map[string]any{"_id": row["_id"]}})
		size += len(cursor.Current)
	}
	if err := cursor.Err(); err != nil {
		return copied, safeError(err)
	}
	err := flush()
	return copied, err
}

func (s *Session) deleteUnmatched(ctx context.Context, src, dst changesource.Table) error {
	projection := options.Find().SetBatchSize(128).SetProjection(bson.M{"_id": 1}).SetSort(bson.D{{Key: "_id", Value: 1}})
	cur, err := s.target.Database(dst.Schema).Collection(dst.Name).Find(ctx, bson.D{}, projection)
	if err != nil {
		return safeError(err)
	}
	defer closeCursor(ctx, cur)
	var ids []bson.D
	size := 0
	flush := func() error {
		if len(ids) == 0 {
			return nil
		}
		pipeline := mongo.Pipeline{
			bson.D{{Key: "$documents", Value: bson.M{"$literal": ids}}},
			bson.D{{Key: "$lookup", Value: bson.M{"from": src.Name, "localField": "_id", "foreignField": "_id", "pipeline": mongo.Pipeline{bson.D{{Key: "$project", Value: bson.M{"_id": 1}}}}, "as": "matched"}}},
			bson.D{{Key: "$match", Value: bson.M{"matched": bson.A{}}}},
			bson.D{{Key: "$project", Value: bson.M{"_id": 1}}},
		}
		cur, err := s.sourceDatabase(src.Schema).Aggregate(ctx, pipeline)
		if err != nil {
			return safeError(err)
		}
		defer closeCursor(ctx, cur)
		var tx changesource.Transaction
		for cur.Next(ctx) {
			id := cur.Current.Lookup("_id")
			id.Value = slices.Clone(id.Value)
			tx.Changes = append(tx.Changes, changesource.Change{Table: src, Op: changesource.OpDelete, Key: map[string]any{"_id": id}})
		}
		if err := cur.Err(); err != nil {
			return safeError(err)
		}
		_, _, err = s.Apply(ctx, tx)
		ids = nil
		size = 0
		return err
	}
	for cur.Next(ctx) {
		id := cur.Current.Lookup("_id")
		if len(ids) >= maxChanges || size+len(id.Value) > maxBatchBytes {
			if err := flush(); err != nil {
				return err
			}
		}
		id.Value = slices.Clone(id.Value)
		ids = append(ids, bson.D{{Key: "_id", Value: id}})
		size += len(id.Value)
	}
	if err := cur.Err(); err != nil {
		return safeError(err)
	}
	return flush()
}

func (s *Session) sourceDatabase(name string) *mongo.Database {
	return s.client.Database(name, options.Database().SetReadPreference(readpref.Primary()).SetReadConcern(readconcern.Majority()))
}
