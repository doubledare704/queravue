package explain

import (
	"encoding/json"
	"regexp"
	"slices"
	"strings"
)

var bracketIdent = regexp.MustCompile(`\[([^\]]+)\]`)

// FilterColumnsBracketed is FilterColumns for SQL Server predicates, where
// identifiers are written [name].
func FilterColumnsBracketed(expr string) []string {
	return FilterColumns(bracketIdent.ReplaceAllString(expr, "`$1`"))
}

// MongoFilterColumns lists the field paths a Mongo filter document tests, sorted
// by name. Logical operators are searched, other operators are not
// field names.
func MongoFilterColumns(filter any) []string {
	var out []string
	var visit func(v any)
	visit = func(v any) {
		switch x := v.(type) {
		case map[string]any:
			keys := SortedKeys(x, nil)
			for _, k := range keys {
				switch {
				case k == "$and" || k == "$or" || k == "$nor":
					visit(x[k])
				case strings.HasPrefix(k, "$"):
				case !slices.Contains(out, k):
					out = append(out, k)
				}
			}
		case []any:
			for _, item := range x {
				visit(item)
			}
		}
	}
	visit(filter)
	return out
}

// MongoFilterColumnsJSON is MongoFilterColumns for a filter in JSON text.
func MongoFilterColumnsJSON(text string) []string {
	var doc any
	if err := json.Unmarshal([]byte(text), &doc); err != nil {
		return nil
	}
	return MongoFilterColumns(doc)
}
