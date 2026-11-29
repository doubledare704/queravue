package explain

import "github.com/doubledare704/queravue/core/internal/engine"

// Figures are the values core derives for one node; nil means not derivable.
type Figures struct {
	SelfMs            *float64
	TimeShare         *float64
	MisestimateFactor *float64
}

// Derived maps node ids to their figures. Ids must be unique (see AssignIDs).
type Derived map[string]Figures

// Derive computes self time, share and misestimate factor for every node.
// Each tree (root, shard, rejected plan) is measured on its own. A tree with
// actual times is shared out by self time; one without, by self cost.
func Derive(p engine.Plan) Derived {
	out := Derived{}
	for _, root := range trees(&p) {
		deriveTree(root, out)
	}
	return out
}

func deriveTree(root *engine.PlanNode, out Derived) {
	var nodes []*engine.PlanNode
	hasTime := false
	Walk(root, func(n *engine.PlanNode) {
		nodes = append(nodes, n)
		hasTime = hasTime || n.ActualTotalMs != nil
	})
	own := make(map[*engine.PlanNode]float64, len(nodes))
	var sum float64
	for _, n := range nodes {
		v, ok := ownFigure(n, hasTime)
		if !ok {
			continue
		}
		own[n] = v
		sum += v
	}
	for _, n := range nodes {
		f := Figures{MisestimateFactor: misestimateFactor(n)}
		if v, ok := own[n]; ok {
			if hasTime {
				f.SelfMs = ptr(v)
			}
			if sum > 0 {
				f.TimeShare = ptr(v / sum)
			}
		}
		if f != (Figures{}) {
			out[n.ID] = f
		}
	}
}

func ownFigure(n *engine.PlanNode, hasTime bool) (float64, bool) {
	figure := costOf
	if hasTime {
		figure = timeOf
	}
	total, ok := figure(n)
	if !ok {
		return 0, false
	}
	for i := range n.Children {
		if c, ok := figure(&n.Children[i]); ok {
			total -= c
		}
	}
	return max(total, 0), true
}

func timeOf(n *engine.PlanNode) (float64, bool) {
	if n.ActualTotalMs == nil {
		return 0, false
	}
	return *n.ActualTotalMs * loopsOf(n), true
}

func costOf(n *engine.PlanNode) (float64, bool) {
	if n.EstimatedTotalCost == nil {
		return 0, false
	}
	return *n.EstimatedTotalCost, true
}

func loopsOf(n *engine.PlanNode) float64 {
	if n.ActualLoops == nil {
		return 1
	}
	return *n.ActualLoops
}

// misestimateFactor floors both sides at one row, so a zero estimate or a
// zero actual never divides by zero and an empty result against an estimate of
// one row is not a miss.
func misestimateFactor(n *engine.PlanNode) *float64 {
	if n.ActualRows == nil || n.EstimatedRows == nil || loopsOf(n) == 0 {
		return nil
	}
	return ptr(max(*n.ActualRows, 1) / max(*n.EstimatedRows, 1))
}

func ptr(v float64) *float64 { return &v }
