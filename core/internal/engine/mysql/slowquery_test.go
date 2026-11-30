package mysql

import (
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestDigestToSlowQueryConvertsPicoseconds(t *testing.T) {
	q := digestToSlowQuery(map[string]string{
		"digest": "abc123", "digest_text": "SELECT * FROM `t` WHERE `id` = ?", "schema_name": "shop",
		"count_star": "4", "sum_timer_wait": "8000000000", "avg_timer_wait": "2000000000", "max_timer_wait": "3500000000",
		"sum_rows_sent": "10", "sum_rows_affected": "2", "first_seen": "1700000000.5", "last_seen": "1700000100",
		"sample": "SELECT * FROM t WHERE id = 7",
	})
	if q.Fingerprint != "abc123" || q.Database != "shop" || q.Sample != "SELECT * FROM t WHERE id = 7" || q.Source != engine.SlowQueryStatementSummary {
		t.Fatalf("query = %+v", q)
	}
	if *q.Calls != 4 || *q.TotalMs != 8 || *q.MeanMs != 2 || *q.MaxMs != 3.5 || *q.Rows != 12 {
		t.Fatalf("figures = %d %v %v %v %d", *q.Calls, *q.TotalMs, *q.MeanMs, *q.MaxMs, *q.Rows)
	}
	if q.FirstSeen == nil || q.FirstSeen.UnixMilli() != 1700000000500 || q.LastSeen.Unix() != 1700000100 {
		t.Fatalf("seen = %v %v", q.FirstSeen, q.LastSeen)
	}
}

func TestDigestToSlowQueryLeavesMissingValuesUnset(t *testing.T) {
	q := digestToSlowQuery(map[string]string{"digest": "d", "digest_text": "SELECT 1", "count_star": "1"})
	if q.TotalMs != nil || q.MaxMs != nil || q.Rows != nil || q.FirstSeen != nil || q.Sample != "" || q.Database != "" {
		t.Fatalf("query = %+v", q)
	}
}
