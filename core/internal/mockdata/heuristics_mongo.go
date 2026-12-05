package mockdata

import (
	"fmt"
	"math"
	"sort"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

type pathTreeNode struct {
	name     string
	stat     *engine.FieldPathStat
	fields   map[string]*pathTreeNode
	elem     *pathTreeNode
	orderIdx int
}

// SuggestCollectionRules builds hierarchical rules from sampled Mongo field paths.
func SuggestCollectionRules(sample engine.FieldPathSample, now time.Time) ([]ColumnRule, []string) {
	if now.IsZero() {
		now = time.Now().UTC()
	}
	if len(sample.Paths) == 0 {
		return nil, []string{"collection has no sampled documents; add rules manually"}
	}

	root := &pathTreeNode{fields: map[string]*pathTreeNode{}}
	for idx, st := range sample.Paths {
		if st.Path == "_id" {
			continue
		}
		segs := strings.Split(st.Path, ".")
		cur := root
		for i, seg := range segs {
			if seg == "" {
				continue
			}
			if seg == "[]" {
				if cur.elem == nil {
					cur.elem = &pathTreeNode{name: "[]", fields: map[string]*pathTreeNode{}, orderIdx: idx}
				}
				cur = cur.elem
			} else {
				ch, ok := cur.fields[seg]
				if !ok {
					ch = &pathTreeNode{name: seg, fields: map[string]*pathTreeNode{}, orderIdx: idx}
					cur.fields[seg] = ch
				}
				cur = ch
			}
			if i == len(segs)-1 {
				stCopy := st
				cur.stat = &stCopy
			}
		}
	}

	var warnings []string
	rules := buildTreeRules(root, now, &warnings)
	return rules, warnings
}

func buildTreeRules(parent *pathTreeNode, now time.Time, warnings *[]string) []ColumnRule {
	children := make([]*pathTreeNode, 0, len(parent.fields))
	for _, ch := range parent.fields {
		children = append(children, ch)
	}
	sort.Slice(children, func(i, j int) bool {
		if children[i].orderIdx != children[j].orderIdx {
			return children[i].orderIdx < children[j].orderIdx
		}
		return children[i].name < children[j].name
	})

	out := make([]ColumnRule, 0, len(children))
	for _, ch := range children {
		rule := buildNodeRule(ch.name, ch, now, warnings)
		out = append(out, rule)
	}
	return out
}

func buildNodeRule(name string, node *pathTreeNode, now time.Time, warnings *[]string) ColumnRule {
	var nullRatio float64
	if node.stat != nil && node.stat.Frequency > 0 && node.stat.Frequency < 1 {
		nullRatio = math.Round((1-node.stat.Frequency)*100) / 100
	}

	if node.elem != nil {
		elemRule := buildNodeRule("", node.elem, now, warnings)
		elemRule.ColumnOrPath = ""
		return ColumnRule{
			ColumnOrPath: name,
			NullRatio:    nullRatio,
			Kind:         RuleArray,
			Array: ArrayRule{
				MinLength: 1,
				MaxLength: 3,
				Element:   &elemRule,
			},
		}
	}

	if len(node.fields) > 0 {
		return ColumnRule{
			ColumnOrPath: name,
			NullRatio:    nullRatio,
			Kind:         RuleDocument,
			Document: DocumentRule{
				Fields: buildTreeRules(node, now, warnings),
			},
		}
	}

	dominant := dominantBSONType(node.stat)
	rule := suggestBSONScalarRule(name, dominant, now, warnings)
	rule.NullRatio = nullRatio
	return rule
}

func dominantBSONType(stat *engine.FieldPathStat) string {
	if stat == nil {
		return "string"
	}
	for _, ft := range stat.Types {
		if ft.Type != "null" && ft.Type != "undefined" {
			return ft.Type
		}
	}
	if len(stat.Types) > 0 {
		return stat.Types[0].Type
	}
	return "string"
}

func suggestBSONScalarRule(name, bsonType string, now time.Time, warnings *[]string) ColumnRule {
	rule := ColumnRule{ColumnOrPath: name}
	fromMs := now.Add(-DefaultTimeWindow).UnixMilli()
	toMs := now.UnixMilli()

	switch bsonType {
	case "objectId":
		rule.Kind = RuleFaker
		rule.FakerKind = "object_id"
	case "bool":
		rule.Kind = RuleFaker
		rule.FakerKind = "bool"
	case "int", "long":
		rule.Kind = RuleIntRange
		rule.IntRange = IntRangeRule{Min: 1, Max: 10000}
	case "double":
		rule.Kind = RuleFloatRange
		rule.FloatRange = FloatRangeRule{Min: 0, Max: 1000}
	case "decimal":
		rule.Kind = RuleDecimalRange
		rule.DecimalRange = DecimalRangeRule{Min: "0.00", Max: "1000.00", Scale: 2}
	case "date", "timestamp":
		if tr, ok := matchTimeName(name, engine.VTimestamptz, bsonType, fromMs, toMs); ok {
			rule.Kind = RuleTimeRange
			rule.TimeRange = tr
		} else {
			rule.Kind = RuleTimeRange
			rule.TimeRange = TimeRangeRule{FromMs: fromMs, ToMs: toMs}
		}
	case "string":
		if tr, ok := matchTimeName(name, engine.VNull, "", fromMs, toMs); ok {
			rule.Kind = RuleTimeRange
			rule.TimeRange = tr
		} else if fk, ok := matchTextNameFaker(name); ok {
			rule.Kind = RuleFaker
			rule.FakerKind = fk
		} else {
			rule.Kind = RuleFaker
			rule.FakerKind = "word"
		}
	case "object":
		rule.Kind = RuleFaker
		rule.FakerKind = "json_object"
	case "array":
		rule.Kind = RuleArray
		rule.Array = ArrayRule{
			MinLength: 1,
			MaxLength: 3,
			Element:   &ColumnRule{Kind: RuleFaker, FakerKind: "word"},
		}
	default:
		rule.Kind = RuleSkip
		if name != "" {
			*warnings = append(*warnings, fmt.Sprintf("field %q (%s) has no default rule and was skipped", name, bsonType))
		}
	}
	return rule
}
