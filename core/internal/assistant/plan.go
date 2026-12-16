package assistant

import (
	"fmt"
	"strings"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const maxPlanDepth = 32

func renderPlan(p *queravuev1.Plan, s Scrubber) string {
	if p.GetRoot() == nil {
		return ""
	}
	var b strings.Builder
	writePlanNode(&b, p.GetRoot(), 0, s)
	for _, f := range p.GetFindings() {
		fmt.Fprintf(&b, "finding on %s: %s\n", f.GetNodeId(), s.Message(f.GetMessage()))
	}
	return b.String()
}

func writePlanNode(b *strings.Builder, n *queravuev1.PlanNode, depth int, s Scrubber) {
	if depth > maxPlanDepth {
		return
	}
	b.WriteString(strings.Repeat("  ", depth))
	b.WriteString(s.Message(n.GetLabel()))
	if n.GetObject() != "" {
		b.WriteString(" on " + s.Message(n.GetObject()))
	}
	if n.GetIndex() != "" {
		b.WriteString(" using " + s.Message(n.GetIndex()))
	}
	if n.EstimatedRows != nil {
		fmt.Fprintf(b, " est_rows=%.0f", n.GetEstimatedRows())
	}
	if n.EstimatedTotalCost != nil {
		fmt.Fprintf(b, " cost=%.2f", n.GetEstimatedTotalCost())
	}
	if n.ActualRows != nil {
		fmt.Fprintf(b, " actual_rows=%.0f", n.GetActualRows())
	}
	if n.ActualTotalMs != nil {
		fmt.Fprintf(b, " time_ms=%.2f", n.GetActualTotalMs())
	}
	if n.GetIo() != "" {
		b.WriteString(" io=" + s.Message(n.GetIo()))
	}
	for _, d := range n.GetDetails() {
		fmt.Fprintf(b, " %s=%s", d.GetKey(), s.Message(d.GetValue()))
	}
	b.WriteByte('\n')
	for _, c := range n.GetChildren() {
		writePlanNode(b, c, depth+1, s)
	}
}
