package schemadiff

import (
	"maps"
	"slices"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func (d *differ) diffMongo() {
	src := indexCollections(d.source.Collections)
	tgt := indexCollections(d.target.Collections)
	srcViews := nameSet(d.source.Views)
	tgtViews := nameSet(d.target.Views)
	srcTS := nameSet(d.source.TimeSeries)
	tgtTS := nameSet(d.target.TimeSeries)
	for _, s := range d.source.Collections {
		if _, ok := tgt[s.Name]; ok {
			continue
		}
		switch {
		case tgtViews[s.Name]:
			d.add(phaseUnsupported, changeID("create_collection", s.Name), s.Name, nil,
				pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, "target already has a view with this name")
		case tgtTS[s.Name]:
			d.add(phaseUnsupported, changeID("create_collection", s.Name), s.Name, nil,
				pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, "target already has a time-series collection with this name")
		default:
			d.createCollection(s)
		}
	}
	for _, t := range d.target.Collections {
		if _, ok := src[t.Name]; ok {
			continue
		}
		switch {
		case srcViews[t.Name]:
			d.add(phaseUnsupported, changeID("drop_collection", t.Name), t.Name, nil,
				pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, "source has a view with this name")
		case srcTS[t.Name]:
			d.add(phaseUnsupported, changeID("drop_collection", t.Name), t.Name, nil,
				pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, "source has a time-series collection with this name")
		default:
			d.add(phaseDropTable, changeID("drop_collection", t.Name), t.Name,
				&pb.SchemaChange{Change: &pb.SchemaChange_DropCollection{DropCollection: &pb.DropCollection{}}},
				pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE, "drops the collection and its documents")
		}
	}
	for _, s := range d.source.Collections {
		if t, ok := tgt[s.Name]; ok {
			d.diffCollection(s, *t)
		}
	}
}

func nameSet(names []string) map[string]bool {
	m := make(map[string]bool, len(names))
	for _, n := range names {
		m[n] = true
	}
	return m
}

func indexCollections(colls []Collection) map[string]*Collection {
	m := make(map[string]*Collection, len(colls))
	for i := range colls {
		m[colls[i].Name] = &colls[i]
	}
	return m
}

func (d *differ) createCollection(s Collection) {
	if s.Capped {
		d.add(phaseUnsupported, changeID("create_collection", s.Name), s.Name, nil,
			pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, "creating capped collections is not migrated")
		return
	}
	id := changeID("create_collection", s.Name)
	d.add(phaseCreateTable, id, s.Name,
		&pb.SchemaChange{Change: &pb.SchemaChange_CreateCollection{CreateCollection: &pb.CreateCollection{}}},
		pb.ChangeRisk_CHANGE_RISK_SAFE, "")
	for _, ix := range s.Indexes {
		d.add(phaseAddConstraint, changeID("add_index", s.Name, ix.Name), s.Name,
			&pb.SchemaChange{Change: &pb.SchemaChange_AddIndex{AddIndex: &pb.AddIndex{Index: mongoIndexSpec(ix)}}},
			pb.ChangeRisk_CHANGE_RISK_SAFE, "", id)
	}
	if s.Validation.Validator != "" {
		d.add(phaseAddConstraint, changeID("set_validation", s.Name), s.Name,
			&pb.SchemaChange{Change: &pb.SchemaChange_SetValidation{SetValidation: &pb.SetValidationChange{Rule: protoValidationRule(s.Validation)}}},
			pb.ChangeRisk_CHANGE_RISK_SAFE, "", id)
	}
}

func (d *differ) diffCollection(s, t Collection) {
	if s.Capped != t.Capped {
		d.add(phaseUnsupported, changeID("alter_collection", t.Name), t.Name, nil,
			pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, "cannot change capped option on an existing collection")
	}
	d.diffMongoIndexes(s, t)
	d.diffValidation(s, t)
}

func (d *differ) diffMongoIndexes(s, t Collection) {
	srcIdx := make(map[string]engine.IndexSpec, len(s.Indexes))
	for _, ix := range s.Indexes {
		srcIdx[ix.Name] = ix
	}
	tgtIdx := make(map[string]engine.IndexSpec, len(t.Indexes))
	for _, ix := range t.Indexes {
		tgtIdx[ix.Name] = ix
	}
	for _, ix := range t.Indexes {
		if want, ok := srcIdx[ix.Name]; ok && sameMongoIndex(want, ix) {
			continue
		}
		d.add(phaseDropConstraint, changeID("drop_index", t.Name, ix.Name), t.Name,
			&pb.SchemaChange{Change: &pb.SchemaChange_DropIndex{DropIndex: &pb.DropIndexChange{Name: ix.Name}}},
			pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE, "drops the index")
	}
	for _, ix := range s.Indexes {
		var deps []string
		if have, ok := tgtIdx[ix.Name]; ok {
			if sameMongoIndex(ix, have) {
				continue
			}
			deps = append(deps, changeID("drop_index", t.Name, have.Name))
		}
		d.add(phaseAddConstraint, changeID("add_index", s.Name, ix.Name), s.Name,
			&pb.SchemaChange{Change: &pb.SchemaChange_AddIndex{AddIndex: &pb.AddIndex{Index: mongoIndexSpec(ix)}}},
			pb.ChangeRisk_CHANGE_RISK_SAFE, "", deps...)
	}
}

func sameMongoIndex(a, b engine.IndexSpec) bool {
	return a.Unique == b.Unique &&
		a.PartialPredicate == b.PartialPredicate &&
		slices.Equal(a.Keys, b.Keys) &&
		maps.Equal(a.Options, b.Options)
}

func (d *differ) diffValidation(s, t Collection) {
	sv := normalizeValidationRule(s.Validation)
	tv := normalizeValidationRule(t.Validation)
	if sv == tv {
		return
	}
	if sv.Validator == "" {
		d.add(phaseDropConstraint, changeID("remove_validation", t.Name), t.Name,
			&pb.SchemaChange{Change: &pb.SchemaChange_SetValidation{SetValidation: &pb.SetValidationChange{Rule: &pb.ValidationRule{}}}},
			pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE, "removes the collection validator")
		return
	}
	risk, reason := validationRisk(sv, tv)
	d.add(phaseAddConstraint, changeID("set_validation", s.Name), s.Name,
		&pb.SchemaChange{Change: &pb.SchemaChange_SetValidation{SetValidation: &pb.SetValidationChange{Rule: protoValidationRule(sv)}}},
		risk, reason)
}

func validationRisk(want, have engine.ValidationRule) (pb.ChangeRisk, string) {
	enforced := want.Level != "off" && want.Action != "warn"
	if have.Validator == "" {
		if !enforced {
			return pb.ChangeRisk_CHANGE_RISK_SAFE, ""
		}
		return pb.ChangeRisk_CHANGE_RISK_LOSSY, "adding a validator may reject writes to existing documents"
	}
	if want.Validator == have.Validator {
		if levelRank(want.Level) > levelRank(have.Level) || actionRank(want.Action) > actionRank(have.Action) {
			return pb.ChangeRisk_CHANGE_RISK_LOSSY, "tightening validation level or action may reject writes"
		}
		return pb.ChangeRisk_CHANGE_RISK_SAFE, ""
	}
	if !enforced {
		return pb.ChangeRisk_CHANGE_RISK_SAFE, ""
	}
	return pb.ChangeRisk_CHANGE_RISK_LOSSY, "changing a validator may tighten validation and reject writes"
}

func levelRank(level string) int {
	switch level {
	case "off":
		return 0
	case "moderate":
		return 1
	default:
		return 2
	}
}

func actionRank(action string) int {
	switch action {
	case "warn":
		return 0
	default:
		return 1
	}
}

func mongoIndexSpec(ix engine.IndexSpec) *pb.IndexSpec {
	keys := make([]*pb.IndexKey, len(ix.Keys))
	for i, k := range ix.Keys {
		keys[i] = &pb.IndexKey{Name: k.Name, Kind: mongoKeyKind(k.Kind), IsExpression: k.IsExpression}
	}
	return &pb.IndexSpec{
		Name: ix.Name, Keys: keys, Unique: ix.Unique, Method: ix.Method,
		PartialPredicate: ix.PartialPredicate, Options: cloneOptions(ix.Options),
	}
}

func mongoKeyKind(k engine.IndexKeyKind) pb.IndexKeyKind {
	switch k {
	case engine.IndexKeyDescending:
		return pb.IndexKeyKind_INDEX_KEY_KIND_DESCENDING
	case engine.IndexKeyHashed:
		return pb.IndexKeyKind_INDEX_KEY_KIND_HASHED
	case engine.IndexKeyText:
		return pb.IndexKeyKind_INDEX_KEY_KIND_TEXT
	case engine.IndexKeyGeo2DSphere:
		return pb.IndexKeyKind_INDEX_KEY_KIND_GEO_2DSPHERE
	default:
		return pb.IndexKeyKind_INDEX_KEY_KIND_ASCENDING
	}
}

func protoValidationRule(r engine.ValidationRule) *pb.ValidationRule {
	return &pb.ValidationRule{
		Validator: r.Validator,
		Level:     protoValidationLevel(r.Level),
		Action:    protoValidationAction(r.Action),
	}
}

func protoValidationLevel(level string) pb.ValidationLevel {
	switch level {
	case "off":
		return pb.ValidationLevel_VALIDATION_LEVEL_OFF
	case "moderate":
		return pb.ValidationLevel_VALIDATION_LEVEL_MODERATE
	case "strict":
		return pb.ValidationLevel_VALIDATION_LEVEL_STRICT
	default:
		return pb.ValidationLevel_VALIDATION_LEVEL_UNSPECIFIED
	}
}

func protoValidationAction(action string) pb.ValidationAction {
	switch action {
	case "error":
		return pb.ValidationAction_VALIDATION_ACTION_ERROR
	case "warn":
		return pb.ValidationAction_VALIDATION_ACTION_WARN
	default:
		return pb.ValidationAction_VALIDATION_ACTION_UNSPECIFIED
	}
}
