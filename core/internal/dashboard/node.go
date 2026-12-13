package dashboard

import (
	"bytes"
	"encoding/json"
	"io"
	"strings"
)

// Bounds against hostile files; the file size cap already limits the total.
const (
	maxDepth       = 32
	maxNodes       = 20000
	maxStringBytes = 64 << 10
	maxNumberChars = 32
)

type nodeKind uint8

const (
	kindObject nodeKind = iota
	kindArray
	kindString
	kindNumber
	kindLiteral
)

// node is an ordered JSON value, so unknown keys keep their position.
type node struct {
	kind    nodeKind
	members []member
	items   []*node
	text    string
}

type member struct {
	key string
	val *node
}

func (n *node) get(key string) *node {
	for _, m := range n.members {
		if m.key == key {
			return m.val
		}
	}
	return nil
}

func object(members ...member) *node { return &node{kind: kindObject, members: members} }
func array(items ...*node) *node     { return &node{kind: kindArray, items: items} }
func text(s string) *node            { return &node{kind: kindString, text: s} }
func number(s string) *node          { return &node{kind: kindNumber, text: s} }
func field(key string, v *node) member {
	return member{key: key, val: v}
}

func literal(b bool) *node {
	if b {
		return &node{kind: kindLiteral, text: "true"}
	}
	return &node{kind: kindLiteral, text: "false"}
}

type parser struct {
	dec   *json.Decoder
	nodes int
}

func parseNode(data []byte) (*node, *Error) {
	p := &parser{dec: json.NewDecoder(bytes.NewReader(data))}
	p.dec.UseNumber()
	root, err := p.value(0)
	if err != nil {
		return nil, err
	}
	if _, tokErr := p.dec.Token(); tokErr != io.EOF {
		return nil, invalid("file: unexpected data after the JSON value")
	}
	return root, nil
}

func (p *parser) value(depth int) (*node, *Error) {
	if p.nodes++; p.nodes > maxNodes {
		return nil, invalid("file: more than %d values", maxNodes)
	}
	tok, err := p.dec.Token()
	if err != nil {
		return nil, invalid("file: not valid JSON: %v", err)
	}
	switch t := tok.(type) {
	case json.Delim:
		if depth >= maxDepth {
			return nil, invalid("file: nested deeper than %d levels", maxDepth)
		}
		if t == '{' {
			return p.object(depth)
		}
		return p.array(depth)
	case string:
		if len(t) > maxStringBytes {
			return nil, invalid("file: a string is longer than %d bytes", maxStringBytes)
		}
		return text(t), nil
	case json.Number:
		if len(t) > maxNumberChars {
			return nil, invalid("file: a number is longer than %d characters", maxNumberChars)
		}
		return number(t.String()), nil
	case bool:
		return literal(t), nil
	}
	return &node{kind: kindLiteral, text: "null"}, nil
}

func (p *parser) object(depth int) (*node, *Error) {
	n := object()
	seen := map[string]bool{}
	for p.dec.More() {
		tok, err := p.dec.Token()
		key, ok := tok.(string)
		if err != nil || !ok {
			return nil, invalid("file: not valid JSON: expected a key")
		}
		if seen[key] {
			return nil, invalid("file: duplicate key %.40q", key)
		}
		seen[key] = true
		v, verr := p.value(depth + 1)
		if verr != nil {
			return nil, verr
		}
		n.members = append(n.members, member{key, v})
	}
	if _, err := p.dec.Token(); err != nil {
		return nil, invalid("file: not valid JSON: %v", err)
	}
	return n, nil
}

func (p *parser) array(depth int) (*node, *Error) {
	n := array()
	for p.dec.More() {
		v, err := p.value(depth + 1)
		if err != nil {
			return nil, err
		}
		n.items = append(n.items, v)
	}
	if _, err := p.dec.Token(); err != nil {
		return nil, invalid("file: not valid JSON: %v", err)
	}
	return n, nil
}

func quote(s string) string {
	var b bytes.Buffer
	enc := json.NewEncoder(&b)
	enc.SetEscapeHTML(false)
	_ = enc.Encode(s)
	return strings.TrimSuffix(b.String(), "\n")
}

func (n *node) render() []byte {
	var b bytes.Buffer
	n.write(&b, 0)
	b.WriteByte('\n')
	return b.Bytes()
}

func (n *node) write(b *bytes.Buffer, depth int) {
	switch n.kind {
	case kindString:
		b.WriteString(quote(n.text))
	case kindNumber, kindLiteral:
		b.WriteString(n.text)
	case kindObject:
		if len(n.members) == 0 {
			b.WriteString("{}")
			return
		}
		b.WriteString("{\n")
		for i, m := range n.members {
			indent(b, depth+1)
			b.WriteString(quote(m.key))
			b.WriteString(": ")
			m.val.write(b, depth+1)
			separator(b, i == len(n.members)-1)
		}
		indent(b, depth)
		b.WriteByte('}')
	case kindArray:
		if len(n.items) == 0 {
			b.WriteString("[]")
			return
		}
		b.WriteString("[\n")
		for i, item := range n.items {
			indent(b, depth+1)
			item.write(b, depth+1)
			separator(b, i == len(n.items)-1)
		}
		indent(b, depth)
		b.WriteByte(']')
	}
}

func indent(b *bytes.Buffer, depth int) {
	for range depth {
		b.WriteString("  ")
	}
}

func separator(b *bytes.Buffer, last bool) {
	if last {
		b.WriteByte('\n')
		return
	}
	b.WriteString(",\n")
}

func oversizedString(n *node) bool {
	switch n.kind {
	case kindString:
		return len(n.text) > maxStringBytes
	case kindObject:
		for _, m := range n.members {
			if len(m.key) > maxStringBytes || oversizedString(m.val) {
				return true
			}
		}
	case kindArray:
		for _, item := range n.items {
			if oversizedString(item) {
				return true
			}
		}
	}
	return false
}
