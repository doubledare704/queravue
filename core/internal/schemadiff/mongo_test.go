package schemadiff_test

import (
	"context"
	"errors"
	"slices"
	"sync/atomic"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/schemadiff"
)

type fakeMongoReader struct {
	collections []engine.CollectionSpec
	indexes     map[string][]engine.IndexInfo
	validators  map[string]engine.ValidationRule
	valErr      error
}

func (f *fakeMongoReader) ListCollections(_ context.Context, _ string) ([]engine.CollectionSpec, error) {
	return f.collections, nil
}

func (*fakeMongoReader) CreateCollection(context.Context, string, string, bool) (string, error) {
	return "", nil
}

func (*fakeMongoReader) DropCollection(context.Context, string, string, bool) (string, error) {
	return "", nil
}

func (f *fakeMongoReader) ListIndexes(_ context.Context, _, _, coll string) ([]engine.IndexInfo, error) {
	return f.indexes[coll], nil
}

func (f *fakeMongoReader) GetValidation(_ context.Context, _, coll string) (engine.ValidationRule, error) {
	if f.valErr != nil {
		return engine.ValidationRule{}, f.valErr
	}
	return f.validators[coll], nil
}

func (*fakeMongoReader) SetValidation(context.Context, string, string, engine.ValidationRule, bool) (string, error) {
	return "", nil
}

func TestReadMongoSnapshotAndNormalization(t *testing.T) {
	r := &fakeMongoReader{
		collections: []engine.CollectionSpec{
			{Name: "system.views", Type: engine.ObjectTypeView},
			{Name: "active_users", Type: engine.ObjectTypeView},
			{Name: "metrics", Type: engine.ObjectTypeTimeSeries},
			{Name: "users", Type: engine.ObjectTypeCollection},
		},
		indexes: map[string][]engine.IndexInfo{
			"users": {
				{IsPrimary: true, Spec: engine.IndexSpec{Name: "_id_", Keys: []engine.IndexKey{{Name: "_id"}}}},
				{Spec: engine.IndexSpec{
					Name:             "email_1",
					Keys:             []engine.IndexKey{{Name: "email", Kind: engine.IndexKeyAscending}},
					Unique:           true,
					PartialPredicate: `{"b": 1, "a": 2}`,
					Options:          map[string]string{"sparse": "false", "expireAfterSeconds": "60"},
				}},
			},
		},
		validators: map[string]engine.ValidationRule{
			"users": {Validator: `{"$jsonSchema": {"required": ["email"], "bsonType": "object"}}`},
		},
	}

	snap, err := schemadiff.ReadMongo(context.Background(), r, r, r, "appdb")
	if err != nil {
		t.Fatalf("ReadMongo: %v", err)
	}
	if snap.Family != schemadiff.Mongo || snap.Database != "appdb" {
		t.Fatalf("snap header = %+v", snap)
	}
	if !slices.Equal(snap.Views, []string{"active_users"}) {
		t.Errorf("Views = %v, want [active_users]", snap.Views)
	}
	if snap.Unsupported["time_series"] != 1 {
		t.Errorf("Unsupported = %v, want time_series=1", snap.Unsupported)
	}
	if len(snap.Collections) != 1 || snap.Collections[0].Name != "users" {
		t.Fatalf("Collections = %+v", snap.Collections)
	}
	coll := snap.Collections[0]
	if len(coll.Indexes) != 1 || coll.Indexes[0].Name != "email_1" {
		t.Fatalf("Indexes = %+v", coll.Indexes)
	}
	ix := coll.Indexes[0]
	if ix.PartialPredicate != `{"a":2,"b":1}` {
		t.Errorf("PartialPredicate = %q, want canonical JSON", ix.PartialPredicate)
	}
	if _, hasSparse := ix.Options["sparse"]; hasSparse || ix.Options["expireAfterSeconds"] != "60" {
		t.Errorf("Options = %v, want sparse=false dropped", ix.Options)
	}
	if coll.Validation.Level != "strict" || coll.Validation.Action != "error" {
		t.Errorf("Validation defaults = %+v, want strict/error", coll.Validation)
	}
	if coll.Validation.Validator != `{"$jsonSchema":{"bsonType":"object","required":["email"]}}` {
		t.Errorf("Validator = %q, want sorted keys", coll.Validation.Validator)
	}

	// Unsupported validator server records unsupported count instead of failing.
	r.valErr = &engine.Error{Kind: engine.KindUnsupported, Msg: "no validators"}
	snap2, err := schemadiff.ReadMongo(context.Background(), r, r, r, "appdb")
	if err != nil {
		t.Fatalf("ReadMongo unsupported validator: %v", err)
	}
	if snap2.Unsupported["validators"] != 1 {
		t.Errorf("Unsupported = %v, want validators=1", snap2.Unsupported)
	}
	if !slices.Equal(snap2.TimeSeries, []string{"metrics"}) {
		t.Errorf("TimeSeries = %v, want [metrics]", snap2.TimeSeries)
	}
}

type countingMongoReader struct {
	fakeMongoReader
	getValidationCalls atomic.Int32
}

func (c *countingMongoReader) GetValidation(ctx context.Context, db, coll string) (engine.ValidationRule, error) {
	c.getValidationCalls.Add(1)
	return c.fakeMongoReader.GetValidation(ctx, db, coll)
}

func TestReadMongoUsesSpecValidationAndCancels(t *testing.T) {
	rule := engine.ValidationRule{Validator: `{"$jsonSchema":{"bsonType":"object"}}`, Level: "strict", Action: "error"}
	r := &countingMongoReader{
		fakeMongoReader: fakeMongoReader{
			collections: []engine.CollectionSpec{
				{Name: "a", Type: engine.ObjectTypeCollection, Validation: &rule},
				{Name: "b", Type: engine.ObjectTypeCollection, Validation: &rule},
			},
		},
	}
	snap, err := schemadiff.ReadMongo(context.Background(), r, r, r, "appdb")
	if err != nil {
		t.Fatalf("ReadMongo: %v", err)
	}
	if got := r.getValidationCalls.Load(); got != 0 {
		t.Errorf("GetValidation called %d times, want 0 when CollectionSpec.Validation is set", got)
	}
	if len(snap.Collections) != 2 || snap.Collections[0].Validation.Validator == "" {
		t.Fatalf("Collections = %+v", snap.Collections)
	}

	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := schemadiff.ReadMongo(ctx, r, r, r, "appdb"); !errors.Is(err, context.Canceled) {
		t.Errorf("cancelled ReadMongo err = %v, want context.Canceled", err)
	}
}

func TestDiffMongoMixedFamilyAndEqualNormalized(t *testing.T) {
	mixed := schemadiff.Diff(&schemadiff.Snapshot{Family: schemadiff.Mongo}, &schemadiff.Snapshot{Family: schemadiff.Postgres})
	if len(mixed.Changes) != 1 || mixed.Changes[0].GetId() != "unsupported:families" || mixed.Changes[0].GetRisk() != pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED {
		t.Fatalf("mixed family = %+v", mixed.Changes)
	}

	src := &schemadiff.Snapshot{
		Family: schemadiff.Mongo, Database: "db",
		Collections: []schemadiff.Collection{{
			Name:       "orders",
			Indexes:    []engine.IndexSpec{{Name: "cust_1", Keys: []engine.IndexKey{{Name: "cust"}}}},
			Validation: engine.ValidationRule{Validator: `{"$jsonSchema":{"b":1,"a":2}}`},
		}},
	}
	tgt := &schemadiff.Snapshot{
		Family: schemadiff.Mongo, Database: "db",
		Collections: []schemadiff.Collection{{
			Name:       "orders",
			Indexes:    []engine.IndexSpec{{Name: "cust_1", Keys: []engine.IndexKey{{Name: "cust"}}, Options: map[string]string{"hidden": "false"}}},
			Validation: engine.ValidationRule{Validator: `{"$jsonSchema": {"a": 2, "b": 1}}`, Level: "strict", Action: "error"},
		}},
	}
	schemadiff.Normalize(src)
	schemadiff.Normalize(tgt)
	if res := schemadiff.Diff(src, tgt); len(res.Changes) != 0 {
		t.Fatalf("equal normalized snapshots produced %+v", res.Changes)
	}
}

func TestDiffMongoRisksAndDependencies(t *testing.T) {
	type wantItem struct {
		id   string
		risk pb.ChangeRisk
		deps []string
	}
	tests := []struct {
		name string
		src  []schemadiff.Collection
		tgt  []schemadiff.Collection
		want []wantItem
	}{
		{
			name: "create collection with index and validator is SAFE with dependsOn",
			src: []schemadiff.Collection{{
				Name:       "orders",
				Indexes:    []engine.IndexSpec{{Name: "total_desc", Keys: []engine.IndexKey{{Name: "total", Kind: engine.IndexKeyDescending}}}},
				Validation: engine.ValidationRule{Validator: `{"$jsonSchema":{"bsonType":"object"}}`},
			}},
			want: []wantItem{
				{id: "create_collection:orders", risk: pb.ChangeRisk_CHANGE_RISK_SAFE},
				{id: "add_index:orders.total_desc", risk: pb.ChangeRisk_CHANGE_RISK_SAFE, deps: []string{"create_collection:orders"}},
				{id: "set_validation:orders", risk: pb.ChangeRisk_CHANGE_RISK_SAFE, deps: []string{"create_collection:orders"}},
			},
		},
		{
			name: "create capped collection is UNSUPPORTED",
			src:  []schemadiff.Collection{{Name: "events", Capped: true}},
			want: []wantItem{{id: "create_collection:events", risk: pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED}},
		},
		{
			name: "drop collection is DESTRUCTIVE",
			tgt:  []schemadiff.Collection{{Name: "legacy"}},
			want: []wantItem{{id: "drop_collection:legacy", risk: pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE}},
		},
		{
			name: "capped mismatch is UNSUPPORTED",
			src:  []schemadiff.Collection{{Name: "logs", Capped: true}},
			tgt:  []schemadiff.Collection{{Name: "logs", Capped: false}},
			want: []wantItem{{id: "alter_collection:logs", risk: pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED}},
		},
		{
			name: "changed index emits DESTRUCTIVE drop then SAFE add depending on drop",
			src: []schemadiff.Collection{{
				Name:    "users",
				Indexes: []engine.IndexSpec{{Name: "idx", Keys: []engine.IndexKey{{Name: "email"}}, Unique: true}},
			}},
			tgt: []schemadiff.Collection{{
				Name:    "users",
				Indexes: []engine.IndexSpec{{Name: "idx", Keys: []engine.IndexKey{{Name: "email"}}, Unique: false}},
			}},
			want: []wantItem{
				{id: "drop_index:users.idx", risk: pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE},
				{id: "add_index:users.idx", risk: pb.ChangeRisk_CHANGE_RISK_SAFE, deps: []string{"drop_index:users.idx"}},
			},
		},
		{
			name: "remove validator is DESTRUCTIVE",
			src:  []schemadiff.Collection{{Name: "users"}},
			tgt:  []schemadiff.Collection{{Name: "users", Validation: engine.ValidationRule{Validator: `{"$jsonSchema":{}}`}}},
			want: []wantItem{{id: "remove_validation:users", risk: pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE}},
		},
		{
			name: "add enforced validator on existing collection is LOSSY",
			src:  []schemadiff.Collection{{Name: "users", Validation: engine.ValidationRule{Validator: `{"$jsonSchema":{"required":["a"]}}`, Level: "strict", Action: "error"}}},
			tgt:  []schemadiff.Collection{{Name: "users"}},
			want: []wantItem{{id: "set_validation:users", risk: pb.ChangeRisk_CHANGE_RISK_LOSSY}},
		},
		{
			name: "add warn-only validator on existing collection is SAFE",
			src:  []schemadiff.Collection{{Name: "users", Validation: engine.ValidationRule{Validator: `{"$jsonSchema":{"required":["a"]}}`, Level: "strict", Action: "warn"}}},
			tgt:  []schemadiff.Collection{{Name: "users"}},
			want: []wantItem{{id: "set_validation:users", risk: pb.ChangeRisk_CHANGE_RISK_SAFE}},
		},
		{
			name: "tighten validation level is LOSSY",
			src:  []schemadiff.Collection{{Name: "users", Validation: engine.ValidationRule{Validator: `{"$jsonSchema":{}}`, Level: "strict", Action: "error"}}},
			tgt:  []schemadiff.Collection{{Name: "users", Validation: engine.ValidationRule{Validator: `{"$jsonSchema":{}}`, Level: "moderate", Action: "error"}}},
			want: []wantItem{{id: "set_validation:users", risk: pb.ChangeRisk_CHANGE_RISK_LOSSY}},
		},
		{
			name: "relax validation action to warn is SAFE",
			src:  []schemadiff.Collection{{Name: "users", Validation: engine.ValidationRule{Validator: `{"$jsonSchema":{}}`, Level: "strict", Action: "warn"}}},
			tgt:  []schemadiff.Collection{{Name: "users", Validation: engine.ValidationRule{Validator: `{"$jsonSchema":{}}`, Level: "strict", Action: "error"}}},
			want: []wantItem{{id: "set_validation:users", risk: pb.ChangeRisk_CHANGE_RISK_SAFE}},
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			src := &schemadiff.Snapshot{Family: schemadiff.Mongo, Database: "app", Collections: tc.src}
			tgt := &schemadiff.Snapshot{Family: schemadiff.Mongo, Database: "app", Collections: tc.tgt}
			schemadiff.Normalize(src)
			schemadiff.Normalize(tgt)
			res := schemadiff.Diff(src, tgt)
			if len(res.Changes) != len(tc.want) {
				t.Fatalf("got %d changes %+v, want %d", len(res.Changes), res.Changes, len(tc.want))
			}
			for i, w := range tc.want {
				got := res.Changes[i]
				if got.GetId() != w.id || got.GetRisk() != w.risk || !slices.Equal(got.GetDependsOn(), w.deps) {
					t.Errorf("change[%d] = (id=%q, risk=%v, deps=%v), want (id=%q, risk=%v, deps=%v)",
						i, got.GetId(), got.GetRisk(), got.GetDependsOn(), w.id, w.risk, w.deps)
				}
			}
		})
	}
}

func TestDiffMongoShadowedViewAndTimeSeries(t *testing.T) {
	tests := []struct {
		name      string
		src, tgt  schemadiff.Snapshot
		wantID    string
		wantRisk  pb.ChangeRisk
		wantCount int
	}{
		{
			name:   "source view vs target collection is UNSUPPORTED instead of drop",
			src:    schemadiff.Snapshot{Family: schemadiff.Mongo, Database: "app", Views: []string{"foo"}},
			tgt:    schemadiff.Snapshot{Family: schemadiff.Mongo, Database: "app", Collections: []schemadiff.Collection{{Name: "foo"}}},
			wantID: "drop_collection:foo", wantRisk: pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, wantCount: 1,
		},
		{
			name:   "source collection vs target view is UNSUPPORTED instead of create",
			src:    schemadiff.Snapshot{Family: schemadiff.Mongo, Database: "app", Collections: []schemadiff.Collection{{Name: "bar"}}},
			tgt:    schemadiff.Snapshot{Family: schemadiff.Mongo, Database: "app", Views: []string{"bar"}},
			wantID: "create_collection:bar", wantRisk: pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, wantCount: 1,
		},
		{
			name:   "source time-series vs target collection is UNSUPPORTED",
			src:    schemadiff.Snapshot{Family: schemadiff.Mongo, Database: "app", TimeSeries: []string{"metrics"}},
			tgt:    schemadiff.Snapshot{Family: schemadiff.Mongo, Database: "app", Collections: []schemadiff.Collection{{Name: "metrics"}}},
			wantID: "drop_collection:metrics", wantRisk: pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, wantCount: 1,
		},
		{
			name:   "source collection vs target time-series is UNSUPPORTED",
			src:    schemadiff.Snapshot{Family: schemadiff.Mongo, Database: "app", Collections: []schemadiff.Collection{{Name: "metrics"}}},
			tgt:    schemadiff.Snapshot{Family: schemadiff.Mongo, Database: "app", TimeSeries: []string{"metrics"}},
			wantID: "create_collection:metrics", wantRisk: pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, wantCount: 1,
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			res := schemadiff.Diff(&tc.src, &tc.tgt)
			if len(res.Changes) != tc.wantCount {
				t.Fatalf("got %d changes %+v, want %d", len(res.Changes), res.Changes, tc.wantCount)
			}
			got := res.Changes[0]
			if got.GetId() != tc.wantID || got.GetRisk() != tc.wantRisk {
				t.Errorf("got (id=%q, risk=%v), want (id=%q, risk=%v)", got.GetId(), got.GetRisk(), tc.wantID, tc.wantRisk)
			}
		})
	}
}
