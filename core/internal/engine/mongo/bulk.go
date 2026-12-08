package mongo

import (
	"context"
	"errors"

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
			filter, err := c.guardedFilter(op.ID, op.Expected)
			if err != nil {
				return 0, err
			}
			raw, err := parseDocument(op.Document, true, engine.InputDocument)
			if err != nil {
				return 0, c.parseErr(err)
			}
			models = append(models, mongo.NewReplaceOneModel().SetFilter(filter).SetReplacement(raw))
		case engine.BulkDelete:
			filter, err := c.guardedFilter(op.ID, op.Expected)
			if err != nil {
				return 0, err
			}
			models = append(models, mongo.NewDeleteOneModel().SetFilter(filter))
		}
	}
	res, err := coll.BulkWrite(ctx, models, options.BulkWrite().SetOrdered(true))
	var affected uint64
	if res != nil {
		affected = uint64(max(0, res.InsertedCount) + max(0, res.ModifiedCount) + max(0, res.DeletedCount))
	}
	if err != nil {
		var bwe mongo.BulkWriteException
		if errors.As(err, &bwe) && len(bwe.WriteErrors) > 0 && bwe.WriteErrors[0].Index >= 0 {
			affected = uint64(bwe.WriteErrors[0].Index) //nolint:gosec // checked >= 0
		}
		return affected, c.fail("bulk_write", err)
	}
	return affected, nil
}

func (c *Conn) guardedFilter(idDoc, expectedDoc engine.Document) (bson.D, error) {
	idVal, err := parseValue(idDoc, engine.InputFilter)
	if err != nil {
		return nil, c.parseErr(err)
	}
	if expectedDoc == "" {
		return bson.D{{Key: "_id", Value: idVal}}, nil
	}
	expectedRaw, err := parseDocument(expectedDoc, false, engine.InputDocument)
	if err != nil {
		return nil, c.parseErr(err)
	}
	return guard(idVal, expectedRaw), nil
}
