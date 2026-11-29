package engine

import (
	"context"
	"time"
)

// MetricUnit mirrors queravue.v1.MetricUnit.
type MetricUnit int

// Metric units. MetricPercent values are ratios from 0 to 1.
const (
	MetricCount MetricUnit = iota + 1
	MetricPerSecond
	MetricBytes
	MetricPercent
	MetricMilliseconds
	MetricSeconds
)

// MetricKind mirrors queravue.v1.MetricKind.
type MetricKind int

// Metric kinds. Core turns MetricCounter samples into rates.
const (
	MetricGauge MetricKind = iota + 1
	MetricCounter
)

// MetricGroup mirrors queravue.v1.MetricGroup.
type MetricGroup int

// Metric groups.
const (
	MetricGroupConnections MetricGroup = iota + 1
	MetricGroupThroughput
	MetricGroupCache
	MetricGroupMemory
	MetricGroupReplication
	MetricGroupStorage
	MetricGroupLocks
	MetricGroupOther
)

// Metric keys shared by every engine that can report them (ADR 0027 §3).
const (
	MetricConnectionsActive     = "connections.active"
	MetricConnectionsOpen       = "connections.open"
	MetricConnectionsMax        = "connections.max"
	MetricQueriesPerSec         = "throughput.queries_per_sec"
	MetricCommitsPerSec         = "throughput.commits_per_sec"
	MetricOpsPerSec             = "throughput.ops_per_sec"
	MetricCacheHitRatio         = "cache.hit_ratio"
	MetricMemoryUsedBytes       = "memory.used_bytes"
	MetricReplicationLagSeconds = "replication.lag_seconds"
)

// MetricDescriptor describes one metric.
type MetricDescriptor struct {
	Key, Label, Description string
	Unit                    MetricUnit
	Kind                    MetricKind
	Group                   MetricGroup
}

// MetricSample holds raw values by key: counters as their current total,
// gauges as their value. Missing keys are unknown.
type MetricSample struct {
	At     time.Time
	Values map[string]float64
}

// Activity is one server session or running statement. Query is shown to the
// user and never logged.
type Activity struct {
	ID, User, Database, Client, State, Query, Wait string
	StartedAt                                      *time.Time
	Duration                                       *time.Duration
	Details                                        []StatEntry
	Cancellable                                    bool
}

// Monitor is implemented by Conns with CapMonitor (ADR 0027). It runs on the
// dedicated monitoring connection, never on the user's session Conn.
type Monitor interface {
	MetricCatalog() []MetricDescriptor
	SampleMetrics(ctx context.Context) (MetricSample, error)
	ListActivity(ctx context.Context, includeIdle bool) ([]Activity, error)
}

// ActivityKiller is implemented by Monitors that can stop a running query.
// It has no capability of its own; the API layer finds it with As.
type ActivityKiller interface {
	CancelActivity(ctx context.Context, id string, terminate bool) error
}

// SlowQuerySourceKind mirrors queravue.v1.SlowQuerySourceKind.
type SlowQuerySourceKind int

// Slow query sources.
const (
	SlowQueryStatementSummary SlowQuerySourceKind = iota + 1
	SlowQueryProfiler
	SlowQuerySlowlog
	SlowQueryRunning
)

// SlowQuerySource is one source; when Available is false, Reason says why
// and Hint how to fix it.
type SlowQuerySource struct {
	Kind      SlowQuerySourceKind
	Name      string
	Available bool
	Reason    error
	Hint      string
}

// SlowQuerySort mirrors queravue.v1.SlowQuerySort.
type SlowQuerySort int

// Slow query orders, all descending.
const (
	SlowQueryByTotalTime SlowQuerySort = iota + 1
	SlowQueryByMeanTime
	SlowQueryByCalls
)

// SlowQueryRequest selects slow queries; empty Sources means every available
// one.
type SlowQueryRequest struct {
	Sort     SlowQuerySort
	Limit    int
	Database string
	Sources  []SlowQuerySourceKind
}

// SlowQuery is one statement shape. Text and Sample are shown to the user and
// never logged.
type SlowQuery struct {
	Fingerprint, Text, Sample  string
	Calls, Rows                *uint64
	TotalMs, MeanMs, MaxMs     *float64
	Database, User, Collection string
	FirstSeen, LastSeen        *time.Time
	Source                     SlowQuerySourceKind
	Details                    []StatEntry
}

// SlowQueryLister is implemented by Conns with CapSlowQueries.
type SlowQueryLister interface {
	SlowQuerySources(ctx context.Context) ([]SlowQuerySource, error)
	ListSlowQueries(ctx context.Context, req SlowQueryRequest) ([]SlowQuery, error)
}

// TopologyKind mirrors queravue.v1.TopologyKind.
type TopologyKind int

// Topology kinds.
const (
	TopologyStandalone TopologyKind = iota + 1
	TopologyReplicaSet
	TopologySharded
	TopologyPrimaryReplica
	TopologyRedisCluster
	TopologySentinel
)

// TopologyGroupKind mirrors queravue.v1.TopologyGroupKind.
type TopologyGroupKind int

// Topology group kinds.
const (
	TopologyGroupReplicaSet TopologyGroupKind = iota + 1
	TopologyGroupShard
	TopologyGroupConfig
	TopologyGroupRouters
	TopologyGroupSentinels
)

// TopologyRole mirrors queravue.v1.TopologyRole; a Redis master is
// TopologyPrimary.
type TopologyRole int

// Topology roles.
const (
	TopologyPrimary TopologyRole = iota + 1
	TopologySecondary
	TopologyArbiter
	TopologyHidden
	TopologyDelayed
	TopologyRouter
	TopologyConfig
	TopologyReplica
	TopologySentinelNode
)

// TopologyMember is one server; nil figures are not reported.
type TopologyMember struct {
	ID, Address, State, SyncSource, Version string
	Role                                    TopologyRole
	Healthy, IsCurrent                      bool
	LagSeconds, Priority                    *float64
	Votes                                   *uint32
	UptimeSeconds                           *uint64
	Details                                 []StatEntry
}

// TopologyGroup is one replica set, shard, config set, router set or
// sentinel set.
type TopologyGroup struct {
	Name    string
	Kind    TopologyGroupKind
	Members []TopologyMember
	Details []StatEntry
}

// Topology is a deployment's layout (ADR 0027 §8).
type Topology struct {
	Kind            TopologyKind
	Groups          []TopologyGroup
	CurrentMemberID string
	ReadPreference  string
	Details         []StatEntry
}

// TopologyInspector is implemented by Conns with CapTopology.
type TopologyInspector interface {
	Topology(ctx context.Context) (Topology, error)
}
