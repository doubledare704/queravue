package mongo

import (
	"context"
	"fmt"
	"sort"
	"strconv"

	"go.mongodb.org/mongo-driver/v2/bson"
	"go.mongodb.org/mongo-driver/v2/mongo"

	"github.com/doubledare704/queravue/core/internal/engine"
)

var _ engine.CollectionManager = (*Conn)(nil)

func (c *Conn) resolveDB(op, database string) (*mongo.Database, error) {
	cl, err := c.live(op)
	if err != nil {
		return nil, err
	}
	if database == "" {
		database = c.defaultDB
	}
	if database == "" {
		return nil, engine.Errorf(engine.KindInvalidConfig, c.id, op, "database is required")
	}
	return cl.Database(database), nil
}

// ListCollections reads collection specs and validators in one listCollections round trip without document count fan-out.
func (c *Conn) ListCollections(ctx context.Context, database string) ([]engine.CollectionSpec, error) {
	db, err := c.resolveDB("list collections", database)
	if err != nil {
		return nil, err
	}
	specs, err := db.ListCollectionSpecifications(ctx, bson.D{})
	if err != nil {
		return nil, c.fail("list collections", err)
	}
	out := make([]engine.CollectionSpec, len(specs))
	for i, s := range specs {
		o := schemaObjectFromSpec(s)
		spec := engine.CollectionSpec{Name: o.Name, Type: o.Type, Capped: o.Capped}
		if o.Type == engine.ObjectTypeCollection {
			rule, err := validationRuleFromOptions(s.Options)
			if err != nil {
				return nil, engine.Errorf(engine.KindServer, c.id, "list collections", "render validator for %s: %v", o.Name, err)
			}
			spec.Validation = &rule
		}
		out[i] = spec
	}
	sort.Slice(out, func(i, j int) bool { return out[i].Name < out[j].Name })
	return out, nil
}

// CreateCollection returns the mongosh preview text and only mutates the database when dryRun is false.
func (c *Conn) CreateCollection(ctx context.Context, database, collection string, dryRun bool) (string, error) {
	coll, err := c.coll("create collection", database, collection)
	if err != nil {
		return "", err
	}
	statement := fmt.Sprintf("db.getSiblingDB(%s).createCollection(%s)",
		strconv.Quote(coll.Database().Name()), strconv.Quote(collection))
	if dryRun {
		return statement, nil
	}
	if err := coll.Database().CreateCollection(ctx, collection); err != nil {
		return statement, c.fail("create collection", err)
	}
	return statement, nil
}

// DropCollection returns the mongosh preview text and only drops the collection when dryRun is false.
func (c *Conn) DropCollection(ctx context.Context, database, collection string, dryRun bool) (string, error) {
	coll, err := c.coll("drop collection", database, collection)
	if err != nil {
		return "", err
	}
	statement := fmt.Sprintf("db.getSiblingDB(%s).getCollection(%s).drop()",
		strconv.Quote(coll.Database().Name()), strconv.Quote(collection))
	if dryRun {
		return statement, nil
	}
	if err := coll.Drop(ctx); err != nil {
		return statement, c.fail("drop collection", err)
	}
	return statement, nil
}
