package readonly

import "encoding/json"

// SQL Mode never emits these; refusing them guards against a translator bug
// turning a read into a write or server-side code (ADR 0038 §3).
var forbiddenMongoOperators = map[string]bool{"$out": true, "$merge": true, "$function": true, "$accumulator": true, "$where": true}

// ForbiddenMongoOperator names the first write or server-side-code operator
// in a filter or pipeline, or "" when there is none.
func ForbiddenMongoOperator(ejson string) string {
	if ejson == "" {
		return ""
	}
	var v any
	if json.Unmarshal([]byte(ejson), &v) != nil {
		return "an unreadable filter or pipeline"
	}
	return forbiddenKey(v)
}

func forbiddenKey(v any) string {
	switch v := v.(type) {
	case map[string]any:
		for k, inner := range v {
			if forbiddenMongoOperators[k] {
				return k
			}
			if op := forbiddenKey(inner); op != "" {
				return op
			}
		}
	case []any:
		for _, inner := range v {
			if op := forbiddenKey(inner); op != "" {
				return op
			}
		}
	}
	return ""
}
