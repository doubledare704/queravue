package syncpg

import (
	"testing"

	"github.com/doubledare704/queravue/core/internal/changesource"
)

func TestBuildCopyWavesOrderingAndCycles(t *testing.T) {
	orgs := &ResolvedTable{Target: changesource.Table{Schema: "public", Name: "orgs"}}
	users := &ResolvedTable{Target: changesource.Table{Schema: "public", Name: "users"}}
	orders := &ResolvedTable{Target: changesource.Table{Schema: "public", Name: "orders"}}
	audit := &ResolvedTable{Target: changesource.Table{Schema: "public", Name: "audit"}}

	edges := []ForeignKeyEdge{
		{ConstraintName: "users_org_fk", Child: users.Target, Parent: orgs.Target},
		{ConstraintName: "orders_user_fk", Child: orders.Target, Parent: users.Target},
	}

	waves, err := BuildCopyWaves([]*ResolvedTable{orders, users, orgs, audit}, edges)
	if err != nil {
		t.Fatalf("BuildCopyWaves: %v", err)
	}
	if len(waves) != 3 {
		t.Fatalf("waves = %d, want 3", len(waves))
	}
	// Wave 0: audit, orgs (independent roots)
	if len(waves[0].Tables) != 2 || waves[0].Tables[0].Target.Name != "audit" || waves[0].Tables[1].Target.Name != "orgs" {
		t.Fatalf("unexpected wave 0: %+v", waves[0].Tables)
	}
	// Wave 1: users
	if len(waves[1].Tables) != 1 || waves[1].Tables[0].Target.Name != "users" {
		t.Fatalf("unexpected wave 1: %+v", waves[1].Tables)
	}
	// Wave 2: orders
	if len(waves[2].Tables) != 1 || waves[2].Tables[0].Target.Name != "orders" {
		t.Fatalf("unexpected wave 2: %+v", waves[2].Tables)
	}

	// Non-deferrable self-reference must fail.
	_, err = BuildCopyWaves([]*ResolvedTable{users}, []ForeignKeyEdge{
		{ConstraintName: "users_mgr_fk", Child: users.Target, Parent: users.Target, Deferrable: false},
	})
	if pf, ok := AsPreflightFailure(err); !ok || pf.Kind != ErrKindPreflightFailed {
		t.Fatalf("expected non-deferrable self-ref failure, got %v", err)
	}

	// Deferrable self-reference produces DeferConstraints=true wave.
	waves, err = BuildCopyWaves([]*ResolvedTable{users}, []ForeignKeyEdge{
		{ConstraintName: "users_mgr_fk", Child: users.Target, Parent: users.Target, Deferrable: true},
	})
	if err != nil {
		t.Fatalf("deferrable self-ref failed: %v", err)
	}
	if len(waves) != 1 || !waves[0].DeferConstraints {
		t.Fatalf("expected 1 deferred wave, got %+v", waves)
	}
}
