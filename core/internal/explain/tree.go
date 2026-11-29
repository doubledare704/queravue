// Package explain derives figures and findings from engine plans and converts
// them to the wire format (ADR 0026). It knows no engine.
package explain

import (
	"fmt"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// Detail keys that explainers set on PlanNode.Details so findings stay engine-neutral.
const (
	DetailSchema        = "schema"
	DetailSchemaUnknown = "schema_unknown"
	DetailFilter        = "filter"
	DetailFilterColumns = "filter_columns"
	DetailSpilledToDisk = "spilled_to_disk"
)

// DetailValue returns the first detail with key.
func DetailValue(n engine.PlanNode, key string) (string, bool) {
	for _, d := range n.Details {
		if d.Key == key {
			return d.Value, true
		}
	}
	return "", false
}

// Walk visits n and its descendants in pre-order.
func Walk(n *engine.PlanNode, visit func(*engine.PlanNode)) {
	visit(n)
	for i := range n.Children {
		Walk(&n.Children[i], visit)
	}
}

func trees(p *engine.Plan) []*engine.PlanNode {
	out := []*engine.PlanNode{&p.Root}
	for i := range p.Shards {
		out = append(out, &p.Shards[i].Root)
	}
	for i := range p.Rejected {
		out = append(out, &p.Rejected[i])
	}
	return out
}

// AssignIDs gives every node an id unique within the plan, keeping ids that
// are already unique.
func AssignIDs(p *engine.Plan) {
	seen := map[string]bool{}
	next := 0
	for _, root := range trees(p) {
		Walk(root, func(n *engine.PlanNode) {
			if n.ID != "" && !seen[n.ID] {
				seen[n.ID] = true
				return
			}
			for {
				next++
				id := fmt.Sprintf("n%d", next)
				if !seen[id] {
					n.ID = id
					seen[id] = true
					return
				}
			}
		})
	}
}

// Indented holds one line of a text plan tree with its nesting depth.
type Indented struct {
	Depth int
	Node  engine.PlanNode
}

// BuildTree turns pre-order lines with depths into a tree under root. A line
// deeper than its predecessor by more than one level attaches to that
// predecessor. The first line is the root.
func BuildTree(lines []Indented) (engine.PlanNode, bool) {
	if len(lines) == 0 {
		return engine.PlanNode{}, false
	}
	type frame struct {
		depth int
		path  []int
	}
	root := lines[0].Node
	stack := []frame{{depth: lines[0].Depth}}
	nodeAt := func(path []int) *engine.PlanNode {
		n := &root
		for _, i := range path {
			n = &n.Children[i]
		}
		return n
	}
	for _, l := range lines[1:] {
		for len(stack) > 1 && stack[len(stack)-1].depth >= l.Depth {
			stack = stack[:len(stack)-1]
		}
		parent := nodeAt(stack[len(stack)-1].path)
		parent.Children = append(parent.Children, l.Node)
		path := append(append([]int(nil), stack[len(stack)-1].path...), len(parent.Children)-1)
		stack = append(stack, frame{depth: l.Depth, path: path})
	}
	return root, true
}
