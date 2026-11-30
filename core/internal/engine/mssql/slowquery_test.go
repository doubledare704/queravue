package mssql

import (
	"database/sql"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestQueryStatsToSlowQueryConvertsMicroseconds(t *testing.T) {
	seen := time.Unix(1700000000, 0)
	q := queryStatsToSlowQuery("0xABCDEF0123456789", "SELECT 1", "shop",
		sql.NullFloat64{Float64: 4, Valid: true}, sql.NullFloat64{Float64: 8000, Valid: true},
		sql.NullFloat64{Float64: 3500, Valid: true}, sql.NullFloat64{Float64: 20, Valid: true},
		sql.NullTime{Time: seen, Valid: true}, sql.NullTime{}, queryStatsSourceName)
	if q.Source != engine.SlowQueryStatementSummary || q.Fingerprint != "0xABCDEF0123456789" || q.Database != "shop" {
		t.Fatalf("query = %+v", q)
	}
	if *q.Calls != 4 || *q.TotalMs != 8 || *q.MeanMs != 2 || *q.MaxMs != 3.5 || *q.Rows != 20 || q.FirstSeen == nil || q.LastSeen != nil {
		t.Fatalf("figures = %+v", q)
	}
	if q.Details[0].Value != queryStatsSourceName {
		t.Fatalf("details = %+v", q.Details)
	}
}

func TestQueryStatsToSlowQueryLeavesUnknownValuesUnset(t *testing.T) {
	q := queryStatsToSlowQuery("h", "t", "", sql.NullFloat64{}, sql.NullFloat64{}, sql.NullFloat64{}, sql.NullFloat64{}, sql.NullTime{}, sql.NullTime{}, queryStoreSourceName)
	if q.Calls != nil || q.TotalMs != nil || q.MeanMs != nil || q.MaxMs != nil || q.Rows != nil {
		t.Fatalf("query = %+v", q)
	}
}

func TestStandaloneTopology(t *testing.T) {
	up := uint64(30)
	got := standaloneTopology("SQL1", "16.0.1000", &up)
	member := got.Groups[0].Members[0]
	if got.Kind != engine.TopologyStandalone || got.CurrentMemberID != "SQL1" || !member.IsCurrent || *member.UptimeSeconds != 30 {
		t.Fatalf("topology = %+v", got)
	}
}
