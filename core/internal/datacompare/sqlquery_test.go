package datacompare

import (
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

func TestSelectRowsBoundsLeadKeyColumnForIndexRange(t *testing.T) {
	side := func(keys ...string) *sqlSide {
		return &sqlSide{
			Endpoint: Endpoint{Dialect: sqldialect.For(sqlsplit.Postgres), Table: &pb.TableRef{Table: "t"}},
			names:    keys, keyNames: keys,
		}
	}
	one, two := engine.Int(1), engine.Int(2)
	cases := []struct {
		name         string
		side         *sqlSide
		lower, upper []engine.Value
		want         string
		wantParams   int
	}{
		{"single key range", side("id"), []engine.Value{one}, []engine.Value{two},
			`SELECT "id" FROM "t" WHERE ("id" > $1) AND ("id" <= $2) ORDER BY "id" ASC`, 2},
		{"composite key range", side("a", "b"), []engine.Value{one, one}, []engine.Value{two, two},
			`SELECT "a", "b" FROM "t" WHERE ("a" >= $1 AND (("a" > $2) OR ("a" = $3 AND "b" > $4))) AND ` +
				`("a" <= $5 AND (("a" < $6) OR ("a" = $7 AND "b" < $8) OR ("a" = $9 AND "b" = $10))) ORDER BY "a" ASC, "b" ASC`, 10},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got, params := tc.side.selectRows(tc.lower, tc.upper, 0)
			if got != tc.want || len(params) != tc.wantParams {
				t.Fatalf("got %q with %d params, want %q with %d", got, len(params), tc.want, tc.wantParams)
			}
		})
	}
}
