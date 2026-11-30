package explain

import (
	"encoding/json"
	"slices"
	"sort"
	"strconv"
	"strings"
	"unicode"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// Number returns m[key] when it is a JSON number.
func Number(m map[string]any, key string) *float64 {
	switch v := m[key].(type) {
	case float64:
		return &v
	case json.Number:
		if f, err := v.Float64(); err == nil {
			return &f
		}
	}
	return nil
}

// Text returns m[key] when it is a string, else "".
func Text(m map[string]any, key string) string {
	s, _ := m[key].(string)
	return s
}

// Slug turns a label such as "Rows Examined" into a detail key.
func Slug(label string) string {
	var b strings.Builder
	for _, r := range strings.ToLower(label) {
		switch {
		case unicode.IsLetter(r) || unicode.IsDigit(r):
			b.WriteRune(r)
		case b.Len() > 0 && !strings.HasSuffix(b.String(), "_"):
			b.WriteByte('_')
		}
	}
	return strings.TrimSuffix(b.String(), "_")
}

// FormatValue renders a decoded JSON value as one line of detail text.
func FormatValue(v any) string {
	switch x := v.(type) {
	case string:
		return x
	case float64:
		return strconv.FormatFloat(x, 'f', -1, 64)
	case json.Number:
		return x.String()
	case bool:
		return strconv.FormatBool(x)
	case nil:
		return ""
	case []any:
		if parts, ok := scalarStrings(x); ok {
			return strings.Join(parts, ", ")
		}
	}
	b, err := json.Marshal(v)
	if err != nil {
		return ""
	}
	return string(b)
}

func scalarStrings(items []any) ([]string, bool) {
	out := make([]string, 0, len(items))
	for _, it := range items {
		switch it.(type) {
		case map[string]any, []any:
			return nil, false
		}
		out = append(out, FormatValue(it))
	}
	return slices.Clip(out), true
}

// SortedKeys returns the keys of m that are not in skip, in order.
func SortedKeys(m map[string]any, skip map[string]bool) []string {
	keys := make([]string, 0, len(m))
	for k := range m {
		if !skip[k] {
			keys = append(keys, k)
		}
	}
	sort.Strings(keys)
	return keys
}

// PushFilterColumnsToScans copies the filter columns of a Filter node onto the
// scan it filters, for engines that print the predicate on a parent node.
func PushFilterColumnsToScans(root *engine.PlanNode) {
	Walk(root, func(n *engine.PlanNode) {
		cols, ok := DetailValue(*n, DetailFilterColumns)
		if !ok || n.Operation != engine.PlanFilter {
			return
		}
		target := n
		for len(target.Children) == 1 {
			target = &target.Children[0]
		}
		if target != n && target.Operation == engine.PlanScan && len(target.Children) == 0 {
			if _, has := DetailValue(*target, DetailFilterColumns); !has {
				target.Details = append(target.Details, engine.StatEntry{Key: DetailFilterColumns, Label: "Filter columns", Value: cols})
			}
		}
	})
}

// FilterDetails returns the filter and filter-columns details for a predicate.
func FilterDetails(predicate string, columns func(string) []string) []engine.StatEntry {
	if predicate == "" {
		return nil
	}
	out := []engine.StatEntry{{Key: DetailFilter, Label: "Filter", Value: predicate}}
	if cols := columns(predicate); len(cols) > 0 {
		out = append(out, engine.StatEntry{Key: DetailFilterColumns, Label: "Filter columns", Value: strings.Join(cols, ",")})
	}
	return out
}
