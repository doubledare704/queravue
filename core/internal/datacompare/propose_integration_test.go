//go:build integration

package datacompare

import (
	"errors"
	"testing"

	"github.com/doubledare704/queravue/core/internal/datadiff"
)

func TestIntegrationProposeCrossEnginePostgresToMySQL(t *testing.T) {
	pg, my := sqlCells()[0], sqlCells()[1]
	pgConn, pgNS := pg.scratch(t, "items", "slugs", "nokey")
	myConn, myNS := my.scratch(t, "items", "slugs", "nokey")
	pg.seed(t, pgConn, pgNS, "items", nil)
	my.seed(t, myConn, myNS, "items", nil)
	mustExec(t, pgConn, "CREATE TABLE "+pg.qualified(pgNS, "slugs")+" (slug VARCHAR(20) NOT NULL PRIMARY KEY, qty INT)")
	mustExec(t, myConn, "CREATE TABLE "+my.qualified(myNS, "slugs")+" (slug VARCHAR(20) NOT NULL PRIMARY KEY, qty INT)")
	mustExec(t, pgConn, "CREATE TABLE "+pg.qualified(pgNS, "nokey")+" (v INT)")
	mustExec(t, myConn, "CREATE TABLE "+my.qualified(myNS, "nokey")+" (v INT)")

	source := Side{Endpoint: endpoint(t, pg.id, pgConn, pg.ref(pgNS, "")), Database: "queravue", Schema: pgNS}
	target := Side{Endpoint: endpoint(t, my.id, myConn, my.ref(myNS, "")), Database: myNS, Schema: myNS}
	got, err := Propose(t.Context(), source, target, 200)
	if err != nil {
		t.Fatal(err)
	}
	if len(got.Pairs) != 1 || got.Pairs[0].GetSource().GetTable() != "items" || len(got.Pairs[0].GetKeyColumns()) != 1 || got.Pairs[0].GetKeyColumns()[0] != "id" {
		t.Fatalf("pairs = %v, want items keyed on id", got.Pairs)
	}
	refused := map[string]error{}
	for _, refusal := range got.Refused {
		refused[refusal.Table] = refusal.Err
	}
	if !errors.Is(refused["slugs"], datadiff.ErrTypesNotComparable) {
		t.Errorf("slugs refusal = %v, want TYPES_NOT_COMPARABLE", refused["slugs"])
	}
	if !errors.Is(refused["nokey"], datadiff.ErrKeyMissing) {
		t.Errorf("nokey refusal = %v, want KEY_MISSING", refused["nokey"])
	}
}
