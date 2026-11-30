package explain

import (
	"slices"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestFilterColumnsBracketed(t *testing.T) {
	for _, c := range []struct {
		expr string
		want []string
	}{
		{"[db].[dbo].[orders].[status] as [o].[status]='open'", []string{"status"}},
		{"[a]=(5) AND [b] LIKE 'x%' OR [a]>(1)", []string{"a", "b"}},
		{"", nil},
	} {
		if got := FilterColumnsBracketed(c.expr); !slices.Equal(got, c.want) {
			t.Errorf("FilterColumnsBracketed(%q) = %v, want %v", c.expr, got, c.want)
		}
	}
}

func TestMongoFilterColumns(t *testing.T) {
	for _, c := range []struct {
		filter string
		want   []string
	}{
		{`{"label": "x", "n": {"$gt": 5}}`, []string{"label", "n"}},
		{`{"$or": [{"a": 1}, {"$and": [{"b": 2}, {"a.c": 3}]}], "$comment": "x"}`, []string{"a", "b", "a.c"}},
		{`{"$expr": {"$gt": ["$a", 1]}}`, nil},
		{`not json`, nil},
		{`{}`, nil},
	} {
		if got := MongoFilterColumnsJSON(c.filter); !slices.Equal(got, c.want) {
			t.Errorf("MongoFilterColumnsJSON(%s) = %v, want %v", c.filter, got, c.want)
		}
	}
}

func TestSlugAndFormatValue(t *testing.T) {
	if got := Slug("Rows Examined / scan"); got != "rows_examined_scan" {
		t.Errorf("Slug = %q", got)
	}
	for _, c := range []struct {
		in   any
		want string
	}{{"a", "a"}, {1.5, "1.5"}, {true, "true"}, {nil, ""}, {[]any{"x", 2.0}, "x, 2"}, {map[string]any{"k": 1.0}, `{"k":1}`}} {
		if got := FormatValue(c.in); got != c.want {
			t.Errorf("FormatValue(%v) = %q, want %q", c.in, got, c.want)
		}
	}
}

func TestPushFilterColumnsToScans(t *testing.T) {
	scan := engine.PlanNode{Operation: engine.PlanScan, Object: "t"}
	filter := engine.PlanNode{Operation: engine.PlanFilter, Details: FilterDetails("(a = 1)", FilterColumns), Children: []engine.PlanNode{scan}}
	join := engine.PlanNode{Operation: engine.PlanJoin, Children: []engine.PlanNode{filter, {Operation: engine.PlanScan}}}
	PushFilterColumnsToScans(&join)
	if cols, _ := DetailValue(join.Children[0].Children[0], DetailFilterColumns); cols != "a" {
		t.Errorf("scan filter columns = %q", cols)
	}
	if _, ok := DetailValue(join.Children[1], DetailFilterColumns); ok {
		t.Error("an unfiltered scan got filter columns")
	}
	if FilterDetails("", FilterColumns) != nil {
		t.Error("an empty predicate produced details")
	}
}
