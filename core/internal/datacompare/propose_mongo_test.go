package datacompare_test

import (
	"context"
	"errors"
	"slices"
	"testing"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

type fakeCollectionConn struct {
	engine.Conn
	specs []engine.CollectionSpec
}

func (f *fakeCollectionConn) ListCollections(_ context.Context, _ string) ([]engine.CollectionSpec, error) {
	return f.specs, nil
}

func (*fakeCollectionConn) CreateCollection(context.Context, string, string, bool) (string, error) {
	return "", nil
}

func (*fakeCollectionConn) DropCollection(context.Context, string, string, bool) (string, error) {
	return "", nil
}

func mongoSide(specs ...engine.CollectionSpec) datacompare.Side {
	return datacompare.Side{
		Endpoint: datacompare.Endpoint{
			EngineID: "mongodb",
			Conn:     &fakeCollectionConn{specs: specs},
			Begin:    func(ctx context.Context) (context.Context, func(), error) { return ctx, func() {}, nil },
		},
		Database: "app",
	}
}

func TestProposeCollectionsWithIDKey(t *testing.T) {
	src := mongoSide(
		engine.CollectionSpec{Name: "users", Type: engine.ObjectTypeCollection},
		engine.CollectionSpec{Name: "orders", Type: engine.ObjectTypeCollection},
		engine.CollectionSpec{Name: "active_users", Type: engine.ObjectTypeView},
		engine.CollectionSpec{Name: "system.views", Type: engine.ObjectTypeCollection},
		engine.CollectionSpec{Name: "only_source", Type: engine.ObjectTypeCollection},
	)
	tgt := mongoSide(
		engine.CollectionSpec{Name: "orders", Type: engine.ObjectTypeCollection},
		engine.CollectionSpec{Name: "users", Type: engine.ObjectTypeCollection},
		engine.CollectionSpec{Name: "active_users", Type: engine.ObjectTypeView},
		engine.CollectionSpec{Name: "system.views", Type: engine.ObjectTypeCollection},
		engine.CollectionSpec{Name: "only_target", Type: engine.ObjectTypeCollection},
	)

	prop, err := datacompare.Propose(context.Background(), src, tgt, 10)
	if err != nil {
		t.Fatalf("Propose: %v", err)
	}
	if len(prop.Pairs) != 2 {
		t.Fatalf("Pairs = %+v, want 2", prop.Pairs)
	}
	if prop.Pairs[0].GetSource().GetTable() != "orders" || !slices.Equal(prop.Pairs[0].GetKeyColumns(), []string{"_id"}) {
		t.Errorf("pair[0] = %+v", prop.Pairs[0])
	}
	if prop.Pairs[1].GetSource().GetTable() != "users" || !slices.Equal(prop.Pairs[1].GetKeyColumns(), []string{"_id"}) {
		t.Errorf("pair[1] = %+v", prop.Pairs[1])
	}

	limited, err := datacompare.Propose(context.Background(), src, tgt, 1)
	if err != nil || len(limited.Pairs) != 1 || len(limited.Refused) != 1 || !errors.Is(limited.Refused[0].Err, datadiff.ErrInvalid) {
		t.Fatalf("limited = %+v, err=%v", limited, err)
	}

	sqlDialect := sqldialect.For(sqlsplit.SQLite)
	sqlSide := datacompare.Side{Endpoint: datacompare.Endpoint{EngineID: "sqlite", Dialect: sqlDialect}}
	if _, err := datacompare.Propose(context.Background(), sqlSide, tgt, 10); !datacompare.IsUnsupported(err) {
		t.Errorf("SQL vs Mongo error = %v, want unsupported", err)
	}
}
