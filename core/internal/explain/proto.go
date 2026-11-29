package explain

import (
	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Result is a plan with the figures and findings core derived for it.
type Result struct {
	Plan     engine.Plan
	Derived  Derived
	Findings []Finding
}

func protoEnum[P ~int32, E ~int](e E) P {
	return P(e)
}

// ToProto converts a result to the wire message. Engine enums and proto enums
// share their numbers.
func ToProto(r Result) *queravuev1.Plan {
	p := r.Plan
	out := &queravuev1.Plan{
		Root:        nodeToProto(p.Root, r.Derived),
		Mode:        protoEnum[queravuev1.ExplainMode](p.Mode),
		PlanningMs:  p.PlanningMs,
		ExecutionMs: p.ExecutionMs,
		Warnings:    p.Warnings,
		Raw:         p.Raw,
		RawFormat:   protoEnum[queravuev1.PlanRawFormat](p.RawFormat),
	}
	for _, n := range p.Rejected {
		out.Rejected = append(out.Rejected, nodeToProto(n, r.Derived))
	}
	for _, s := range p.Shards {
		out.Shards = append(out.Shards, &queravuev1.ShardPlan{Shard: s.Shard, Root: nodeToProto(s.Root, r.Derived)})
	}
	for _, f := range r.Findings {
		out.Findings = append(out.Findings, &queravuev1.PlanFinding{
			NodeId: f.NodeID, Kind: protoEnum[queravuev1.PlanFindingKind](f.Kind), Message: f.Message,
		})
	}
	return out
}

func nodeToProto(n engine.PlanNode, d Derived) *queravuev1.PlanNode {
	f := d[n.ID]
	out := &queravuev1.PlanNode{
		Id:                   n.ID,
		Operation:            protoEnum[queravuev1.PlanOperation](n.Operation),
		Label:                n.Label,
		Object:               n.Object,
		Index:                n.Index,
		EstimatedRows:        n.EstimatedRows,
		EstimatedStartupCost: n.EstimatedStartupCost,
		EstimatedTotalCost:   n.EstimatedTotalCost,
		ActualRows:           n.ActualRows,
		ActualLoops:          n.ActualLoops,
		ActualTotalMs:        n.ActualTotalMs,
		SelfMs:               f.SelfMs,
		TimeShare:            f.TimeShare,
		MisestimateFactor:    f.MisestimateFactor,
		Io:                   n.IO,
	}
	for _, e := range n.Details {
		out.Details = append(out.Details, &queravuev1.StatEntry{Key: e.Key, Label: e.Label, Value: e.Value})
	}
	for _, c := range n.Children {
		out.Children = append(out.Children, nodeToProto(c, d))
	}
	return out
}

// FromProto converts a wire message back to a result.
func FromProto(p *queravuev1.Plan) Result {
	d := Derived{}
	plan := engine.Plan{
		Root:        nodeFromProto(p.GetRoot(), d),
		Mode:        engine.ExplainMode(p.GetMode()),
		PlanningMs:  p.PlanningMs,
		ExecutionMs: p.ExecutionMs,
		Warnings:    p.GetWarnings(),
		Raw:         p.GetRaw(),
		RawFormat:   engine.PlanRawFormat(p.GetRawFormat()),
	}
	for _, n := range p.GetRejected() {
		plan.Rejected = append(plan.Rejected, nodeFromProto(n, d))
	}
	for _, s := range p.GetShards() {
		plan.Shards = append(plan.Shards, engine.ShardPlan{Shard: s.GetShard(), Root: nodeFromProto(s.GetRoot(), d)})
	}
	r := Result{Plan: plan, Derived: d}
	for _, f := range p.GetFindings() {
		r.Findings = append(r.Findings, Finding{NodeID: f.GetNodeId(), Kind: FindingKind(f.GetKind()), Message: f.GetMessage()})
	}
	return r
}

func nodeFromProto(n *queravuev1.PlanNode, d Derived) engine.PlanNode {
	out := engine.PlanNode{
		ID:                   n.GetId(),
		Operation:            engine.PlanOperation(n.GetOperation()),
		Label:                n.GetLabel(),
		Object:               n.GetObject(),
		Index:                n.GetIndex(),
		EstimatedRows:        n.EstimatedRows,
		EstimatedStartupCost: n.EstimatedStartupCost,
		EstimatedTotalCost:   n.EstimatedTotalCost,
		ActualRows:           n.ActualRows,
		ActualLoops:          n.ActualLoops,
		ActualTotalMs:        n.ActualTotalMs,
		IO:                   n.GetIo(),
	}
	if n.SelfMs != nil || n.TimeShare != nil || n.MisestimateFactor != nil {
		d[out.ID] = Figures{SelfMs: n.SelfMs, TimeShare: n.TimeShare, MisestimateFactor: n.MisestimateFactor}
	}
	for _, e := range n.GetDetails() {
		out.Details = append(out.Details, engine.StatEntry{Key: e.GetKey(), Label: e.GetLabel(), Value: e.GetValue()})
	}
	for _, c := range n.GetChildren() {
		out.Children = append(out.Children, nodeFromProto(c, d))
	}
	return out
}
