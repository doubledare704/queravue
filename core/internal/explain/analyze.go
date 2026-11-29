package explain

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// Analyze assigns ids to p, derives its figures and computes its findings.
func Analyze(ctx context.Context, p engine.Plan, l Lookups) Result {
	AssignIDs(&p)
	d := Derive(p)
	return Result{Plan: p, Derived: d, Findings: Findings(ctx, p, d, l)}
}
