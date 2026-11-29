package mongo

import (
	"testing"

	"go.mongodb.org/mongo-driver/v2/bson"
)

func TestMongoActivityIDs(t *testing.T) {
	for _, tc := range []struct {
		raw         any
		op          string
		active      bool
		id          string
		cancellable bool
	}{
		{int32(5), "query", true, "5", true},
		{int64(5), "command", true, "5", true},
		{int64(1 << 40), "command", true, "1099511627776", false},
		{"shardA:5", "command", true, "shardA:5", true},
		{"shardA:5", "command", false, "shardA:5", false},
		{"shardA:1099511627776", "command", true, "shardA:1099511627776", false},
	} {
		kind, data, err := bson.MarshalValue(tc.raw)
		if err != nil {
			t.Fatal(err)
		}
		id, cancellable := mongoActivityID(bson.RawValue{Type: kind, Value: data}, tc.op, tc.active)
		if id != tc.id || cancellable != tc.cancellable {
			t.Errorf("activity for %v (%T) = %q, %t", tc.raw, tc.raw, id, cancellable)
		}
	}
}
