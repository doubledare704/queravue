package engine

import "context"

// ExplainMode selects whether the explained statement runs (ADR 0026 §1).
type ExplainMode int

// Explain modes; they mirror queravue.v1.ExplainMode.
const (
	ExplainEstimate ExplainMode = iota + 1
	ExplainAnalyze
)

// ExplainOptions is what an Explainer supports. AnalyzeWrites means writes can
// be analysed inside a transaction that is rolled back.
type ExplainOptions struct {
	Modes         []ExplainMode
	AnalyzeWrites bool
}

// SQLExplainTarget is one SQL statement without an EXPLAIN prefix.
type SQLExplainTarget struct {
	Text, Database string
}

// MongoExplainTarget is one Mongo command; BodyJSON is Extended JSON.
type MongoExplainTarget struct {
	Database, Collection, Command, BodyJSON string
}

// ExplainRequest names exactly one of SQL or Mongo. Confirmation is checked by
// the API layer before Explain is called.
type ExplainRequest struct {
	SQL   *SQLExplainTarget
	Mongo *MongoExplainTarget
	Mode  ExplainMode
}

// PlanOperation is a normalised operator category; it mirrors
// queravue.v1.PlanOperation.
type PlanOperation int

// Plan operations.
const (
	PlanScan PlanOperation = iota + 1
	PlanIndexScan
	PlanIndexOnlyScan
	PlanLookup
	PlanJoin
	PlanSort
	PlanAggregate
	PlanFilter
	PlanLimit
	PlanMaterialize
	PlanUnion
	PlanExchange
	PlanWrite
	PlanOther
)

// PlanRawFormat is the format of Plan.Raw.
type PlanRawFormat int

// Raw plan formats.
const (
	PlanRawText PlanRawFormat = iota + 1
	PlanRawJSON
	PlanRawXML
)

// PlanNode holds the figures an engine reports; nil means not reported.
// Derived figures (self time, share, misestimate) are computed by
// core/internal/explain. ActualRows and ActualTotalMs are per loop.
type PlanNode struct {
	ID                   string
	Operation            PlanOperation
	Label                string
	Object               string
	Index                string
	EstimatedRows        *float64
	EstimatedStartupCost *float64
	EstimatedTotalCost   *float64
	ActualRows           *float64
	ActualLoops          *float64
	ActualTotalMs        *float64
	IO                   string
	Details              []StatEntry
	Children             []PlanNode
}

// ShardPlan is one shard's winning plan in a sharded Mongo cluster.
type ShardPlan struct {
	Shard string
	Root  PlanNode
}

// Plan is an engine's plan in the shared tree shape (ADR 0026 §2).
type Plan struct {
	Root        PlanNode
	Mode        ExplainMode
	PlanningMs  *float64
	ExecutionMs *float64
	Rejected    []PlanNode
	Shards      []ShardPlan
	Warnings    []string
	Raw         string
	RawFormat   PlanRawFormat
}

// Explainer is implemented by Conns with CapExplain (ADR 0026). In
// ExplainAnalyze mode a write runs inside a transaction that is always rolled
// back; engines that cannot do that return an UNSUPPORTED error.
type Explainer interface {
	ExplainOptions() ExplainOptions
	Explain(ctx context.Context, req ExplainRequest) (Plan, error)
}
