package mongo

import (
	"errors"
	"fmt"

	"go.mongodb.org/mongo-driver/v2/bson"

	"github.com/doubledare704/queravue/core/internal/engine"
)

type mongoResource struct {
	DB          string
	Collection  string
	Cluster     bool
	AnyResource bool
}

func (r mongoResource) key() string {
	switch {
	case r.AnyResource:
		return "any"
	case r.Cluster:
		return "cluster"
	default:
		return "ns:" + r.DB + "\x00" + r.Collection
	}
}

func (r mongoResource) toGrantObject() engine.GrantObject {
	switch {
	case r.AnyResource:
		return engine.GrantObject{Kind: engine.GrantGlobal, Path: []string{"anyResource"}}
	case r.Cluster:
		return engine.GrantObject{Kind: engine.GrantGlobal, Path: []string{}}
	case r.DB == "" && r.Collection == "":
		return engine.GrantObject{Kind: engine.GrantDatabase, Path: []string{"*"}}
	case r.DB == "" && r.Collection != "":
		return engine.GrantObject{Kind: engine.GrantCollection, Path: []string{"*", r.Collection}}
	case r.Collection == "":
		return engine.GrantObject{Kind: engine.GrantDatabase, Path: []string{r.DB}}
	default:
		return engine.GrantObject{Kind: engine.GrantCollection, Path: []string{r.DB, r.Collection}}
	}
}

func (r mongoResource) toBSON() bson.D {
	switch {
	case r.AnyResource:
		return bson.D{{Key: "anyResource", Value: true}}
	case r.Cluster:
		return bson.D{{Key: "cluster", Value: true}}
	default:
		return bson.D{{Key: "db", Value: r.DB}, {Key: "collection", Value: r.Collection}}
	}
}

func decodeResource(raw bson.Raw) (mongoResource, bool) {
	if b, ok := raw.Lookup("anyResource").BooleanOK(); ok && b {
		return mongoResource{AnyResource: true}, true
	}
	if b, ok := raw.Lookup("cluster").BooleanOK(); ok && b {
		return mongoResource{Cluster: true}, true
	}
	dbVal, dbErr := raw.LookupErr("db")
	collVal, collErr := raw.LookupErr("collection")
	if dbErr != nil && collErr != nil {
		return mongoResource{}, false
	}
	db, _ := dbVal.StringValueOK()
	coll, _ := collVal.StringValueOK()
	return mongoResource{DB: db, Collection: coll}, true
}

func resourceFromGrantObject(obj engine.GrantObject) (mongoResource, error) {
	switch obj.Kind {
	case engine.GrantCollection:
		if len(obj.Path) != 2 || obj.Path[0] == "" || obj.Path[1] == "" {
			return mongoResource{}, errors.New("collection resource needs [database, collection]")
		}
		db := obj.Path[0]
		if db == "*" {
			db = ""
		}
		return mongoResource{DB: db, Collection: obj.Path[1]}, nil
	case engine.GrantDatabase:
		if len(obj.Path) != 1 || obj.Path[0] == "" {
			return mongoResource{}, errors.New("database resource needs [database] or [\"*\"]")
		}
		if obj.Path[0] == "*" {
			return mongoResource{DB: "", Collection: ""}, nil
		}
		return mongoResource{DB: obj.Path[0], Collection: ""}, nil
	case engine.GrantGlobal:
		if len(obj.Path) == 0 {
			return mongoResource{Cluster: true}, nil
		}
		if len(obj.Path) == 1 && obj.Path[0] == "anyResource" {
			return mongoResource{AnyResource: true}, nil
		}
		return mongoResource{}, errors.New("global resource path must be empty (cluster) or [\"anyResource\"]")
	default:
		return mongoResource{}, fmt.Errorf("unsupported grant object kind %d for MongoDB", obj.Kind)
	}
}

func resourceCoverRank(res mongoResource, target mongoResource) (int, bool) {
	switch {
	case res.key() == target.key():
		return 0, true
	case res.AnyResource:
		return 3, true
	case target.AnyResource || target.Cluster:
		return 0, false
	case res.Cluster:
		return 0, false
	case res.DB == "" && res.Collection == "":
		return 2, true
	case target.DB != "" && target.Collection != "" && res.DB == target.DB && res.Collection == "":
		return 1, true
	case target.DB != "" && target.Collection != "" && res.DB == "" && res.Collection == target.Collection:
		return 2, true
	default:
		return 0, false
	}
}

type privilegeEntry struct {
	resource mongoResource
	actions  []string
}

func decodePrivileges(raw bson.Raw, field string) []privilegeEntry {
	docs := rawArrayDocs(raw, field)
	out := make([]privilegeEntry, 0, len(docs))
	for _, d := range docs {
		resDoc, ok := d.Lookup("resource").DocumentOK()
		if !ok {
			continue
		}
		res, ok := decodeResource(resDoc)
		if !ok {
			continue
		}
		actions := rawStrings(d, "actions")
		if len(actions) == 0 {
			continue
		}
		out = append(out, privilegeEntry{resource: res, actions: actions})
	}
	return out
}

func decodeRoleRefs(raw bson.Raw) []roleKey {
	docs := rawArrayDocs(raw, "roles")
	out := make([]roleKey, 0, len(docs))
	for _, d := range docs {
		name, db := rawString(d, "role"), rawString(d, "db")
		if name != "" {
			out = append(out, roleKey{Database: db, Name: name})
		}
	}
	return out
}
