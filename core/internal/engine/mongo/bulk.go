package mongo

import (
	"context"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"
	"go.mongodb.org/mongo-driver/v2/mongo/options"

	"github.com/doubledare704/queravue/core/internal/engine"
)

var _ engine.DocumentBulkWriter = (*Conn)(nil)

// BulkWrite implements engine.DocumentBulkWriter using an ordered MongoDB BulkWrite.
func (c *Conn) BulkWrite(ctx context.Context, db, collection string, ops []engine.BulkWriteOp) (uint64, error) {
	if len(ops) == 0 {
		return 0, nil
	}
	coll, err := c.coll("bulk_write", db, collection)
	if err != nil {
		return 0, err
	}
	models := make([]mongo.WriteModel, 0, len(ops))
	for _, op := range ops {
		switch op.Kind {
		case engine.BulkInsert:
			raw, err := parseDocument(op.Document, true, engine.InputDocument)
			if err != nil {
				return 0, c.parseErr(err)
			}
			models = append(models, mongo.NewInsertOneModel().SetDocument(raw))
		case engine.BulkReplace:
			idVal, err := parseValue(op.ID, engine.InputFilter)
			if err != nil {
				return 0, c.parseErr(err)
			}
			raw, err := parseDocument(op.Document, true, engine.InputDocument)
			if err != nil {
				return 0, c.parseErr(err)
			}
			models = append(models, mongo.NewReplaceOneModel().SetFilter(bson.D{{Key: "_id", Value: idVal}}).SetReplacement(raw))
		case engine.BulkDelete:
			idVal, err := parseValue(op.ID, engine.InputFilter)
			if err != nil {
				return 0, c.parseErr(err)
			}
			models = append(models, mongo.NewDeleteOneModel().SetFilter(bson.D{{Key: "_id", Value: idVal}}))
		}
	}
	res, err := coll.BulkWrite(ctx, models, options.BulkWrite().SetOrdered(true))
	var affected uint64
	if res != nil {
		affected = uint64(max(0, res.InsertedCount) + max(0, res.ModifiedCount) + max(0, res.DeletedCount))
	}
	if err != nil {
		return affected, c.fail("bulk_write", err)
	}
	return affected, nil
}
