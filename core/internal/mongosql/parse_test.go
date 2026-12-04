package mongosql

import (
	"strings"
	"testing"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestParseNestingDepthLimit(t *testing.T) {
	depth := maxExprDepth + 50
	cases := []struct {
		name string
		sql  string
	}{
		{"parens", "SELECT * FROM c WHERE " + strings.Repeat("(", depth) + "a = 1" + strings.Repeat(")", depth)},
		{"not", "SELECT * FROM c WHERE " + strings.Repeat("NOT ", depth) + "a = 1"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			resp := Translate("shop", tc.sql)
			e := resp.GetError()
			if e == nil || e.GetKind() != queravuev1.QueryBuilderErrorKind_QUERY_BUILDER_ERROR_KIND_PARSE {
				t.Fatalf("error = %v, want parse error", e)
			}
			if !strings.Contains(e.GetMessage(), "nesting too deep") {
				t.Fatalf("message = %q, want nesting too deep", e.GetMessage())
			}
		})
	}
}
