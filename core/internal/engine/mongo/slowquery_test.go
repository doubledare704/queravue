package mongo

import (
	"testing"
	"time"

	"go.mongodb.org/mongo-driver/v2/bson"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func i64(v int64) *int64 { return &v }

func TestGroupProfileEntriesByQueryHash(t *testing.T) {
	t0 := time.Unix(1700000000, 0)
	slowCommand := marshalCommand(t, bson.D{{Key: "find", Value: "items"}, {Key: "filter", Value: bson.D{{Key: "sku", Value: "b"}}}})
	entries := []profileEntry{
		{Op: "query", NS: "shop.items", Millis: 120, TS: t0.Add(2 * time.Second), User: "app", NReturned: i64(3), DocsExamined: i64(1000), QueryHash: "H1", PlanSummary: "COLLSCAN"},
		{Op: "query", NS: "shop.items", Millis: 300, TS: t0, NReturned: i64(5), DocsExamined: i64(2000), QueryHash: "H1", PlanSummary: "COLLSCAN", Command: slowCommand},
		{Op: "update", NS: "shop.orders", Millis: 150, TS: t0, PlanCacheShapeHash: "P9"},
		{Op: "remove", NS: "shop.logs", Millis: 101, TS: t0},
	}
	got := groupProfileEntries("shop", entries)
	if len(got) != 3 {
		t.Fatalf("groups = %d", len(got))
	}
	first := got[0]
	if first.Fingerprint != "H1" || first.Collection != "items" || first.Database != "shop" || first.Source != engine.SlowQueryProfiler {
		t.Fatalf("first = %+v", first)
	}
	if *first.Calls != 2 || *first.TotalMs != 420 || *first.MeanMs != 210 || *first.MaxMs != 300 || *first.Rows != 8 {
		t.Fatalf("figures = %d %v %v %v %d", *first.Calls, *first.TotalMs, *first.MeanMs, *first.MaxMs, *first.Rows)
	}
	if first.Sample != `{"find":"items","filter":{"sku":"b"}}` || first.FirstSeen.Unix() != 1700000000 || first.LastSeen.Unix() != 1700000002 {
		t.Fatalf("sample/seen = %q %v %v", first.Sample, first.FirstSeen, first.LastSeen)
	}
	if got[1].Fingerprint != "P9" || got[2].Fingerprint == "" || got[2].Fingerprint == "P9" {
		t.Fatalf("fingerprints = %q %q", got[1].Fingerprint, got[2].Fingerprint)
	}
}

func TestProfileFingerprintFallbackIsStable(t *testing.T) {
	a := profileFingerprint(profileEntry{Op: "query", NS: "a.b"})
	b := profileFingerprint(profileEntry{Op: "query", NS: "a.b", Millis: 5})
	if a != b || a == profileFingerprint(profileEntry{Op: "query", NS: "a.c"}) {
		t.Fatalf("fingerprints = %q %q", a, b)
	}
}

func TestRunningToSlowQuery(t *testing.T) {
	now := time.Unix(1700000010, 0)
	e := currentOpEntry{OpID: bson.RawValue{Type: bson.TypeInt32, Value: bsoncoreInt32(4242)}, Micros: 2500000, NS: "shop.items", Op: "query"}
	q := runningToSlowQuery(e, now)
	if q.Fingerprint != "4242" || q.Database != "shop" || q.Collection != "items" || q.Text != "query shop.items" || q.Source != engine.SlowQueryRunning {
		t.Fatalf("query = %+v", q)
	}
	if *q.TotalMs != 2500 || *q.Calls != 1 || q.FirstSeen.Unix() != 1700000007 && q.FirstSeen.UnixMilli() != 1700000007500 {
		t.Fatalf("figures = %v %d %v", *q.TotalMs, *q.Calls, q.FirstSeen)
	}
}

func bsoncoreInt32(v int32) []byte {
	return []byte{byte(v), byte(v >> 8), byte(v >> 16), byte(v >> 24)}
}

func marshalCommand(t *testing.T, doc bson.D) bson.Raw {
	t.Helper()
	raw, err := bson.Marshal(doc)
	if err != nil {
		t.Fatal(err)
	}
	return raw
}
