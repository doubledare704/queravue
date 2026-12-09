package schemamigrate

import (
	"context"
	"fmt"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

const mongoNonTransactionalWarning = "MongoDB does not run schema changes in a transaction, so statements run one at a time. If one fails, the earlier ones stay applied."

// MongoTarget holds the native capability interfaces used to preview and apply a MongoDB migration.
type MongoTarget struct {
	Collections engine.CollectionManager
	Indexes     engine.IndexWriter
	Validation  engine.ValidationManager
	Database    string
}

// MongoStep pairs a schema change with the dry-run shell statement that previewed it.
type MongoStep struct {
	Item       *pb.SchemaChangeItem
	Collection string
	Statement  sqldialect.Statement
}

// MongoMigration carries the non-transactional preview script and its ordered execution steps.
type MongoMigration struct {
	Script sqldialect.Script
	Steps  []MongoStep
}

// BuildMongo previews selected changes via dryRun without mutating the target.
func BuildMongo(ctx context.Context, target MongoTarget, sel *Selection) (*MongoMigration, error) {
	mig := &MongoMigration{
		Script: sqldialect.Script{
			Statements:    make([]sqldialect.Statement, 0, len(sel.Changes)),
			Warnings:      []string{mongoNonTransactionalWarning},
			Transactional: false,
		},
		Steps: make([]MongoStep, 0, len(sel.Changes)),
	}
	for _, it := range sel.Changes {
		stmt, err := previewMongoStep(ctx, target, it)
		if err != nil {
			return nil, err
		}
		mig.Script.Statements = append(mig.Script.Statements, stmt)
		mig.Steps = append(mig.Steps, MongoStep{Item: it, Collection: it.GetTable().GetTable(), Statement: stmt})
	}
	return mig, nil
}

// ApplyMongo executes steps sequentially and invokes onStep after each attempt for history recording.
func ApplyMongo(ctx context.Context, target MongoTarget, steps []MongoStep, onStep func(stmt string, started time.Time, err error)) (uint32, error) {
	var done uint32
	for _, st := range steps {
		started := time.Now()
		stmt, err := runMongoStep(ctx, target, st.Item, false)
		if stmt == "" {
			stmt = st.Statement.SQL
		}
		if onStep != nil {
			onStep(stmt, started, err)
		}
		if err != nil {
			return done, err
		}
		done++
	}
	return done, nil
}

func previewMongoStep(ctx context.Context, target MongoTarget, it *pb.SchemaChangeItem) (sqldialect.Statement, error) {
	sqlText, err := runMongoStep(ctx, target, it, true)
	if err != nil {
		return sqldialect.Statement{}, err
	}
	return sqldialect.Statement{
		SQL:         sqlText,
		Destructive: isMongoDestructive(it),
		Summary:     mongoStepSummary(it),
	}, nil
}

func runMongoStep(ctx context.Context, target MongoTarget, it *pb.SchemaChangeItem, dryRun bool) (string, error) {
	db := target.Database
	if db == "" {
		db = it.GetTable().GetDatabase()
	}
	coll := it.GetTable().GetTable()
	switch v := it.GetChange().GetChange().(type) {
	case *pb.SchemaChange_CreateCollection:
		if target.Collections == nil {
			return "", unsupported("connection cannot create collections")
		}
		stmt, err := target.Collections.CreateCollection(ctx, db, coll, dryRun)
		return stmt, classifyMongoErr(err)
	case *pb.SchemaChange_DropCollection:
		if target.Collections == nil {
			return "", unsupported("connection cannot drop collections")
		}
		stmt, err := target.Collections.DropCollection(ctx, db, coll, dryRun)
		return stmt, classifyMongoErr(err)
	case *pb.SchemaChange_AddIndex:
		if target.Indexes == nil {
			return "", unsupported("connection cannot create indexes")
		}
		stmt, _, err := target.Indexes.CreateIndex(ctx, db, "", coll, mongoIndexFromProto(v.AddIndex.GetIndex()), dryRun)
		return stmt, classifyMongoErr(err)
	case *pb.SchemaChange_DropIndex:
		if target.Indexes == nil {
			return "", unsupported("connection cannot drop indexes")
		}
		stmt, err := target.Indexes.DropIndex(ctx, db, "", coll, v.DropIndex.GetName(), dryRun)
		return stmt, classifyMongoErr(err)
	case *pb.SchemaChange_SetValidation:
		if target.Validation == nil {
			return "", unsupported("connection does not support collection validation")
		}
		stmt, err := target.Validation.SetValidation(ctx, db, coll, mongoValidationFromProto(v.SetValidation.GetRule()), dryRun)
		return stmt, classifyMongoErr(err)
	default:
		return "", invalid("%s: unsupported Mongo change", it.GetId())
	}
}

func classifyMongoErr(err error) error {
	if err == nil {
		return nil
	}
	if engine.KindOf(err) == engine.KindUnsupported {
		return unsupported("%s", err.Error())
	}
	return err
}

func unsupported(format string, args ...any) *Error {
	return &Error{Kind: pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED, Message: fmt.Sprintf(format, args...)}
}

func isMongoDestructive(it *pb.SchemaChangeItem) bool {
	if it.GetRisk() == pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE || it.GetRisk() == pb.ChangeRisk_CHANGE_RISK_LOSSY {
		return true
	}
	switch it.GetChange().GetChange().(type) {
	case *pb.SchemaChange_DropCollection, *pb.SchemaChange_DropIndex:
		return true
	case *pb.SchemaChange_SetValidation:
		return it.GetChange().GetSetValidation().GetRule().GetValidator() == ""
	}
	return false
}

func mongoStepSummary(it *pb.SchemaChangeItem) string {
	coll := it.GetTable().GetTable()
	switch v := it.GetChange().GetChange().(type) {
	case *pb.SchemaChange_CreateCollection:
		return "Create collection " + coll
	case *pb.SchemaChange_DropCollection:
		return "Drop collection " + coll
	case *pb.SchemaChange_AddIndex:
		return "Create index " + v.AddIndex.GetIndex().GetName() + " on " + coll
	case *pb.SchemaChange_DropIndex:
		return "Drop index " + v.DropIndex.GetName() + " on " + coll
	case *pb.SchemaChange_SetValidation:
		if v.SetValidation.GetRule().GetValidator() == "" {
			return "Remove validator on " + coll
		}
		return "Set validator on " + coll
	}
	return it.GetId()
}

func mongoIndexFromProto(p *pb.IndexSpec) engine.IndexSpec {
	spec := engine.IndexSpec{
		Name: p.GetName(), Unique: p.GetUnique(), Method: p.GetMethod(),
		PartialPredicate: p.GetPartialPredicate(), IncludeColumns: p.GetIncludeColumns(), Options: p.GetOptions(),
	}
	for _, k := range p.GetKeys() {
		spec.Keys = append(spec.Keys, engine.IndexKey{
			Name: k.GetName(), Kind: mongoKeyKindFromProto(k.GetKind()), IsExpression: k.GetIsExpression(),
		})
	}
	return spec
}

func mongoKeyKindFromProto(k pb.IndexKeyKind) engine.IndexKeyKind {
	switch k {
	case pb.IndexKeyKind_INDEX_KEY_KIND_DESCENDING:
		return engine.IndexKeyDescending
	case pb.IndexKeyKind_INDEX_KEY_KIND_HASHED:
		return engine.IndexKeyHashed
	case pb.IndexKeyKind_INDEX_KEY_KIND_TEXT:
		return engine.IndexKeyText
	case pb.IndexKeyKind_INDEX_KEY_KIND_GEO_2DSPHERE:
		return engine.IndexKeyGeo2DSphere
	default:
		return engine.IndexKeyAscending
	}
}

func mongoValidationFromProto(r *pb.ValidationRule) engine.ValidationRule {
	return engine.ValidationRule{
		Validator: r.GetValidator(),
		Level:     mongoValidationLevelFromProto(r.GetLevel()),
		Action:    mongoValidationActionFromProto(r.GetAction()),
	}
}

func mongoValidationLevelFromProto(l pb.ValidationLevel) string {
	switch l {
	case pb.ValidationLevel_VALIDATION_LEVEL_OFF:
		return "off"
	case pb.ValidationLevel_VALIDATION_LEVEL_MODERATE:
		return "moderate"
	case pb.ValidationLevel_VALIDATION_LEVEL_STRICT:
		return "strict"
	default:
		return ""
	}
}

func mongoValidationActionFromProto(a pb.ValidationAction) string {
	switch a {
	case pb.ValidationAction_VALIDATION_ACTION_ERROR:
		return "error"
	case pb.ValidationAction_VALIDATION_ACTION_WARN:
		return "warn"
	default:
		return ""
	}
}
