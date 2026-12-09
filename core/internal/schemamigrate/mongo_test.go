package schemamigrate_test

import (
	"context"
	"errors"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/schemamigrate"
)

type fakeMongoWriter struct {
	calls   []string
	rules   []engine.ValidationRule
	failNth int
}

func (f *fakeMongoWriter) record(op string, dryRun bool) error {
	if dryRun {
		return nil
	}
	f.calls = append(f.calls, op)
	if f.failNth > 0 && len(f.calls) == f.failNth {
		return errors.New("server error")
	}
	return nil
}

func (*fakeMongoWriter) ListCollections(context.Context, string) ([]engine.CollectionSpec, error) {
	return nil, nil
}

func (f *fakeMongoWriter) CreateCollection(_ context.Context, db, coll string, dryRun bool) (string, error) {
	stmt := "db.getSiblingDB(" + db + ").createCollection(" + coll + ")"
	return stmt, f.record("create:"+coll, dryRun)
}

func (f *fakeMongoWriter) DropCollection(_ context.Context, db, coll string, dryRun bool) (string, error) {
	stmt := "db.getSiblingDB(" + db + ").getCollection(" + coll + ").drop()"
	return stmt, f.record("drop:"+coll, dryRun)
}

func (f *fakeMongoWriter) CreateIndex(_ context.Context, db, _, coll string, spec engine.IndexSpec, dryRun bool) (string, string, error) {
	stmt := "db.getSiblingDB(" + db + ").getCollection(" + coll + ").createIndex(" + spec.Name + ")"
	return stmt, spec.Name, f.record("add_idx:"+spec.Name, dryRun)
}

func (f *fakeMongoWriter) DropIndex(_ context.Context, db, _, coll, name string, dryRun bool) (string, error) {
	stmt := "db.getSiblingDB(" + db + ").getCollection(" + coll + ").dropIndex(" + name + ")"
	return stmt, f.record("drop_idx:"+name, dryRun)
}

func (f *fakeMongoWriter) GetValidation(context.Context, string, string) (engine.ValidationRule, error) {
	return engine.ValidationRule{}, nil
}

func (f *fakeMongoWriter) SetValidation(_ context.Context, db, coll string, rule engine.ValidationRule, dryRun bool) (string, error) {
	if !dryRun {
		f.rules = append(f.rules, rule)
	}
	stmt := "db.getSiblingDB(" + db + ").runCommand(collMod:" + coll + ")"
	return stmt, f.record("val:"+coll, dryRun)
}

func mongoTestChanges() []*pb.SchemaChangeItem {
	tbl := &pb.TableRef{Database: "app", Table: "orders"}
	return []*pb.SchemaChangeItem{
		{
			Id: "drop_index:orders.old_ix", Table: tbl, Risk: pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE,
			Change: &pb.SchemaChange{Change: &pb.SchemaChange_DropIndex{DropIndex: &pb.DropIndexChange{Name: "old_ix"}}},
		},
		{
			Id: "create_collection:orders", Table: tbl, Risk: pb.ChangeRisk_CHANGE_RISK_SAFE,
			Change: &pb.SchemaChange{Change: &pb.SchemaChange_CreateCollection{CreateCollection: &pb.CreateCollection{}}},
		},
		{
			Id: "add_index:orders.old_ix", Table: tbl, Risk: pb.ChangeRisk_CHANGE_RISK_SAFE, DependsOn: []string{"drop_index:orders.old_ix"},
			Change: &pb.SchemaChange{Change: &pb.SchemaChange_AddIndex{AddIndex: &pb.AddIndex{Index: &pb.IndexSpec{Name: "old_ix"}}}},
		},
		{
			Id: "set_validation:orders", Table: tbl, Risk: pb.ChangeRisk_CHANGE_RISK_SAFE, DependsOn: []string{"create_collection:orders"},
			Change: &pb.SchemaChange{Change: &pb.SchemaChange_SetValidation{SetValidation: &pb.SetValidationChange{Rule: &pb.ValidationRule{
				Validator: `{"$jsonSchema":{}}`, Level: pb.ValidationLevel_VALIDATION_LEVEL_STRICT, Action: pb.ValidationAction_VALIDATION_ACTION_ERROR,
			}}}},
		},
	}
}

func TestBuildAndApplyMongoMigration(t *testing.T) {
	w := &fakeMongoWriter{}
	sel, err := schemamigrate.Close(mongoTestChanges(), []string{"set_validation:orders"})
	if err != nil {
		t.Fatalf("Close: %v", err)
	}
	if !slices.Equal(sel.Added, []string{"create_collection:orders"}) {
		t.Fatalf("Added = %v, want [create_collection:orders]", sel.Added)
	}
	target := schemamigrate.MongoTarget{Collections: w, Indexes: w, Validation: w, Database: "app"}
	mig, err := schemamigrate.BuildMongo(context.Background(), target, sel)
	if err != nil {
		t.Fatalf("BuildMongo: %v", err)
	}
	if mig.Script.Transactional {
		t.Errorf("Transactional = true, want false")
	}
	if len(mig.Script.Warnings) == 0 || !strings.Contains(mig.Script.Warnings[0], "transaction") {
		t.Errorf("Warnings = %v", mig.Script.Warnings)
	}
	if len(w.calls) != 0 {
		t.Errorf("BuildMongo mutated target: %v", w.calls)
	}
	if len(mig.Steps) != 2 {
		t.Fatalf("Steps = %d, want 2", len(mig.Steps))
	}

	// Production requires confirmation even for SAFE changes.
	var serr *schemamigrate.Error
	if err := schemamigrate.Review(sel, mig.Script, true, false, nil); !errors.As(err, &serr) || serr.Kind != pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED {
		t.Errorf("production review = %v, want CONFIRMATION_REQUIRED", err)
	}
	if err := schemamigrate.Review(sel, mig.Script, true, true, nil); err != nil {
		t.Errorf("confirmed production review = %v", err)
	}

	var logged []string
	executed, err := schemamigrate.ApplyMongo(context.Background(), target, mig.Steps, func(stmt string, _ time.Time, _ error) {
		logged = append(logged, stmt)
	})
	if err != nil || executed != 2 || len(logged) != 2 {
		t.Fatalf("ApplyMongo = (%d, %v), logged=%v", executed, err, logged)
	}

	// Partial failure reports executed < total.
	w2 := &fakeMongoWriter{failNth: 2}
	target2 := schemamigrate.MongoTarget{Collections: w2, Indexes: w2, Validation: w2, Database: "app"}
	executed, err = schemamigrate.ApplyMongo(context.Background(), target2, mig.Steps, nil)
	if err == nil || executed != 1 {
		t.Fatalf("partial ApplyMongo = (%d, %v), want (1, err)", executed, err)
	}
}

func TestBuildMongoMissingValidationManager(t *testing.T) {
	w := &fakeMongoWriter{}
	sel, err := schemamigrate.Close(mongoTestChanges(), []string{"set_validation:orders"})
	if err != nil {
		t.Fatal(err)
	}
	target := schemamigrate.MongoTarget{Collections: w, Indexes: w, Database: "app"}
	_, err = schemamigrate.BuildMongo(context.Background(), target, sel)
	var serr *schemamigrate.Error
	if !errors.As(err, &serr) || serr.Kind != pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED {
		t.Fatalf("got %v, want UNSUPPORTED", err)
	}
}

func TestApplyMongoRemoveValidationClearsLevelAndAction(t *testing.T) {
	w := &fakeMongoWriter{}
	items := []*pb.SchemaChangeItem{{
		Id:    "remove_validation:orders",
		Table: &pb.TableRef{Database: "app", Table: "orders"},
		Risk:  pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE,
		Change: &pb.SchemaChange{Change: &pb.SchemaChange_SetValidation{
			SetValidation: &pb.SetValidationChange{Rule: &pb.ValidationRule{}},
		}},
	}}
	sel, err := schemamigrate.Close(items, []string{"remove_validation:orders"})
	if err != nil {
		t.Fatal(err)
	}
	target := schemamigrate.MongoTarget{Collections: w, Indexes: w, Validation: w, Database: "app"}
	mig, err := schemamigrate.BuildMongo(context.Background(), target, sel)
	if err != nil {
		t.Fatal(err)
	}
	if _, err := schemamigrate.ApplyMongo(context.Background(), target, mig.Steps, nil); err != nil {
		t.Fatal(err)
	}
	if len(w.rules) != 1 || w.rules[0] != (engine.ValidationRule{}) {
		t.Fatalf("SetValidation received %+v, want empty ValidationRule", w.rules)
	}
}
