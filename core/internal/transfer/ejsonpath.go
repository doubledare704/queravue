package transfer

import (
	"bytes"
	"encoding/json"
	"math"
	"strconv"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/mongo"
)

// PathExtractor turns an EJSON document into the values of dotted field paths.
// A "[]" segment visits every element of an array; a number picks one.
type PathExtractor struct {
	root      *pathNode
	count     int
	canonical bool
}

type pathNode struct {
	targets  []int
	children map[string]*pathNode
	wildcard *pathNode
	indices  []indexChild
}

type indexChild struct {
	index int
	node  *pathNode
}

// NewPathExtractor prepares paths; canonical keeps nested values in canonical EJSON, otherwise relaxed.
func NewPathExtractor(paths []string, canonical bool) *PathExtractor {
	root := &pathNode{}
	for i, p := range paths {
		cur := root
		for _, seg := range strings.Split(p, ".") {
			if cur.children == nil {
				cur.children = make(map[string]*pathNode)
			}
			next, ok := cur.children[seg]
			if !ok {
				next = &pathNode{}
				cur.children[seg] = next
				if seg == "[]" {
					cur.wildcard = next
				} else if index, err := strconv.Atoi(seg); err == nil && index >= 0 {
					cur.indices = append(cur.indices, indexChild{index: index, node: next})
				}
			}
			cur = next
		}
		cur.targets = append(cur.targets, i)
	}
	return &PathExtractor{root: root, count: len(paths), canonical: canonical}
}

// Columns are the output columns: one text column per path, since values differ in type across documents.
func (p *PathExtractor) Columns(paths []string) []engine.Column {
	cols := make([]engine.Column, len(paths))
	for i, name := range paths {
		cols[i] = engine.Column{Name: name, Kind: engine.VText}
	}
	return cols
}

// Row returns one value per path; a missing path is NULL.
func (p *PathExtractor) Row(doc engine.Document) ([]engine.Value, error) {
	text := doc
	if !p.canonical {
		relaxed, err := mongo.TranscodeEJSON([]byte(doc), false, false)
		if err != nil {
			return nil, newError(KindParse, "a document is not valid EJSON")
		}
		text = relaxed
	}
	var fields map[string]json.RawMessage
	if err := json.Unmarshal([]byte(text), &fields); err != nil {
		return nil, newError(KindParse, "a document is not valid EJSON")
	}
	row := make([]engine.Value, p.count)
	emit := func(idx int, raw json.RawMessage) {
		row[idx] = scalarOf(raw)
	}
	for seg, child := range p.root.children {
		if raw, ok := fields[seg]; ok {
			walkPath(raw, child, emit)
		}
	}
	return row, nil
}

func walkPath(raw json.RawMessage, n *pathNode, emit func(int, json.RawMessage)) {
	for _, idx := range n.targets {
		emit(idx, raw)
	}
	if len(n.children) == 0 {
		return
	}
	raw = bytes.TrimSpace(raw)
	if len(raw) == 0 {
		return
	}
	switch raw[0] {
	case '{':
		var fields map[string]json.RawMessage
		if json.Unmarshal(raw, &fields) != nil {
			return
		}
		for seg, child := range n.children {
			if v, ok := fields[seg]; ok {
				walkPath(v, child, emit)
			}
		}
	case '[':
		if n.wildcard == nil && len(n.indices) == 0 {
			return
		}
		var items []json.RawMessage
		if json.Unmarshal(raw, &items) != nil {
			return
		}
		for _, ic := range n.indices {
			if ic.index < len(items) {
				walkPath(items[ic.index], ic.node, emit)
			}
		}
		if n.wildcard != nil {
			var collected map[int][]json.RawMessage
			for _, item := range items {
				walkPath(item, n.wildcard, func(target int, v json.RawMessage) {
					if collected == nil {
						collected = make(map[int][]json.RawMessage)
					}
					collected[target] = append(collected[target], v)
				})
			}
			for target, found := range collected {
				joined, _ := json.Marshal(found)
				emit(target, joined)
			}
		}
	}
}

// EJSONScalar converts one canonical EJSON value the way PathExtractor does.
func EJSONScalar(raw json.RawMessage) engine.Value { return scalarOf(raw) }

func scalarOf(raw json.RawMessage) engine.Value {
	raw = bytes.TrimSpace(raw)
	if len(raw) == 0 {
		return engine.Null()
	}
	switch raw[0] {
	case '"':
		var s string
		if json.Unmarshal(raw, &s) != nil {
			return engine.Null()
		}
		return engine.Text(s)
	case 't', 'f':
		return engine.Bool(raw[0] == 't')
	case 'n':
		return engine.Null()
	case '[':
		return engine.JSON(string(raw))
	case '{':
		if v, ok := wrapperScalar(raw); ok {
			return v
		}
		return engine.JSON(string(raw))
	}
	return numberText(string(raw))
}

func numberText(s string) engine.Value {
	if i, err := strconv.ParseInt(s, 10, 64); err == nil {
		return engine.Int(i)
	}
	if f, err := strconv.ParseFloat(s, 64); err == nil {
		return engine.Float(f)
	}
	return engine.Decimal(s)
}

func wrapperScalar(raw json.RawMessage) (engine.Value, bool) {
	var fields map[string]json.RawMessage
	if json.Unmarshal(raw, &fields) != nil || len(fields) != 1 {
		return engine.Value{}, false
	}
	for key, inner := range fields {
		var text string
		isText := json.Unmarshal(inner, &text) == nil
		switch {
		case key == "$oid" && isText:
			return engine.Text(text), true
		case (key == "$numberInt" || key == "$numberLong") && isText:
			i, err := strconv.ParseInt(text, 10, 64)
			return engine.Int(i), err == nil
		case key == "$numberDouble" && isText:
			f, err := strconv.ParseFloat(text, 64)
			if err != nil || math.IsNaN(f) || math.IsInf(f, 0) {
				return engine.Text(text), true
			}
			return engine.Float(f), true
		case key == "$numberDecimal" && isText:
			return engine.Decimal(text), true
		case key == "$date":
			return dateScalar(inner)
		case key == "$uuid" && isText:
			return engine.UUID(text), true
		}
	}
	return engine.Value{}, false
}

func dateScalar(inner json.RawMessage) (engine.Value, bool) {
	var iso string
	if json.Unmarshal(inner, &iso) == nil {
		t, err := time.Parse(time.RFC3339Nano, iso)
		return engine.Timestamptz(t), err == nil
	}
	var millis struct {
		Long string `json:"$numberLong"`
	}
	if json.Unmarshal(inner, &millis) != nil {
		return engine.Value{}, false
	}
	ms, err := strconv.ParseInt(millis.Long, 10, 64)
	return engine.Timestamptz(time.UnixMilli(ms).UTC()), err == nil
}
