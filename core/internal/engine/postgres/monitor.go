package postgres

import (
	"context"
	"errors"
	"strconv"
	"strings"
	"time"

	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

const blocksWrittenPerSec = "postgres.blocks_written_per_sec"

// MetricCatalog describes the cluster-wide statistics and the primary’s reported replay lag.
func (c *Conn) MetricCatalog() []engine.MetricDescriptor {
	return []engine.MetricDescriptor{
		monitorutil.Gauge(engine.MetricConnectionsActive, "Active connections", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Gauge(engine.MetricConnectionsOpen, "Open connections", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Gauge(engine.MetricConnectionsMax, "Connection limit", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Counter(engine.MetricCommitsPerSec, "Transactions committed", engine.MetricGroupThroughput),
		monitorutil.Gauge(engine.MetricCacheHitRatio, "Buffer cache hit ratio", engine.MetricPercent, engine.MetricGroupCache),
		monitorutil.Counter(blocksWrittenPerSec, "Blocks written", engine.MetricGroupStorage),
		monitorutil.Gauge(engine.MetricReplicationLagSeconds, "Replica replay lag", engine.MetricSeconds, engine.MetricGroupReplication),
	}
}

// SampleMetrics keeps database statistics available when an independent source fails.
func (c *Conn) SampleMetrics(ctx context.Context) (engine.MetricSample, error) {
	conn, err := c.live("sample metrics")
	if err != nil {
		return engine.MetricSample{}, err
	}
	values := make(map[string]float64)
	var commits, hits, reads, open, active, limit *float64
	err = conn.QueryRow(ctx, `
		SELECT (SELECT sum(xact_commit) FROM pg_stat_database)::float8,
		       (SELECT sum(blks_hit) FROM pg_stat_database)::float8,
		       (SELECT sum(blks_read) FROM pg_stat_database)::float8,
		       count(*) FILTER (WHERE backend_type = 'client backend')::float8,
		       CASE WHEN count(*) FILTER (WHERE query = '<insufficient privilege>') = 0
		            THEN count(*) FILTER (WHERE state = 'active')::float8 END,
		       current_setting('max_connections')::float8
		  FROM pg_stat_activity
		 WHERE (backend_type = 'client backend' OR (backend_type IS NULL AND datid IS NOT NULL AND usesysid IS NOT NULL))
		   AND application_name IS DISTINCT FROM 'queravue-monitor'`).
		Scan(&commits, &hits, &reads, &open, &active, &limit)
	statsErr := c.monitorError("database statistics", "pg_read_all_stats", err)
	if err == nil {
		if active == nil {
			statsErr = &monitorutil.GrantError{Hint: "pg_read_all_stats"}
		}
		monitorutil.Put(values, engine.MetricCommitsPerSec, commits)
		monitorutil.Put(values, engine.MetricConnectionsOpen, open)
		monitorutil.Put(values, engine.MetricConnectionsActive, active)
		monitorutil.Put(values, engine.MetricConnectionsMax, limit)
		monitorutil.PutHitRatio(values, hits, reads)
	} else if monitorutil.IsNetwork(statsErr) {
		return engine.MetricSample{}, statsErr
	}
	ioErr := c.sampleWrites(ctx, conn, values)
	if monitorutil.IsNetwork(ioErr) {
		return engine.MetricSample{}, ioErr
	}
	var lag *float64
	lagErr := conn.QueryRow(ctx, "SELECT extract(epoch FROM max(replay_lag))::float8 FROM pg_stat_replication").Scan(&lag)
	monitorutil.Put(values, engine.MetricReplicationLagSeconds, lag)
	return engine.MetricSample{Values: values}, errors.Join(statsErr, ioErr, c.monitorError("replication statistics", "pg_read_all_stats", lagErr))
}

func (c *Conn) sampleWrites(ctx context.Context, conn *pgx.Conn, values map[string]float64) error {
	version := conn.PgConn().ParameterStatus("server_version")
	major := postgresMajorVersion(version)
	query := "SELECT (buffers_checkpoint + buffers_clean + buffers_backend)::float8 FROM pg_stat_bgwriter"
	if major >= 17 {
		query = "SELECT sum(writes * op_bytes / current_setting('block_size')::bigint)::float8 FROM pg_stat_io"
		if major >= 18 {
			query = "SELECT (sum(write_bytes) / current_setting('block_size')::numeric)::float8 FROM pg_stat_io"
		}
	}
	var blocks *float64
	if err := conn.QueryRow(ctx, query).Scan(&blocks); err != nil {
		return c.monitorError("I/O statistics", "pg_read_all_stats", err)
	}
	monitorutil.Put(values, blocksWrittenPerSec, blocks)
	return nil
}

func postgresMajorVersion(version string) int {
	suffix := strings.TrimLeft(version, "0123456789")
	major, _ := strconv.Atoi(version[:len(version)-len(suffix)])
	return major
}

// ListActivity leaves restricted activity text unset.
func (c *Conn) ListActivity(ctx context.Context, includeIdle bool) ([]engine.Activity, error) {
	conn, err := c.live("list activity")
	if err != nil {
		return nil, err
	}
	rows, err := conn.Query(ctx, `
		SELECT pid::text, coalesce(usename, ''), coalesce(datname, ''),
		       coalesce(nullif(application_name, ''), client_addr::text, ''),
		       coalesce(state, ''), coalesce(query, ''),
		       CASE WHEN state <> 'idle' THEN query_start END,
		       extract(epoch FROM clock_timestamp() - query_start)::float8,
		       coalesce(concat_ws(': ', wait_event_type, wait_event), ''),
		       coalesce(query = '<insufficient privilege>', false)
		  FROM pg_stat_activity
		 WHERE pid <> pg_backend_pid() AND application_name <> 'queravue-monitor'
		   AND backend_type = 'client backend'
		   AND ($1::bool OR state IS DISTINCT FROM 'idle')`, includeIdle)
	if err != nil {
		return nil, c.monitorError("list activity", "pg_read_all_stats", err)
	}
	defer rows.Close()
	var result []engine.Activity
	var grantErr error
	for rows.Next() {
		var a engine.Activity
		var seconds *float64
		var restricted bool
		if err := rows.Scan(&a.ID, &a.User, &a.Database, &a.Client, &a.State, &a.Query, &a.StartedAt, &seconds, &a.Wait, &restricted); err != nil {
			return result, c.monitorError("list activity", "pg_read_all_stats", err)
		}
		if restricted {
			grantErr = &monitorutil.GrantError{Hint: "pg_read_all_stats"}
			a.Query = ""
			if !includeIdle {
				continue
			}
		}
		if seconds != nil && a.StartedAt != nil {
			d := time.Duration(*seconds * float64(time.Second))
			a.Duration = &d
		}
		a.Cancellable = !restricted
		result = append(result, a)
	}
	return result, errors.Join(grantErr, c.monitorError("list activity", "pg_read_all_stats", rows.Err()))
}

// CancelActivity signals a backend other than the monitoring connection.
func (c *Conn) CancelActivity(ctx context.Context, id string, terminate bool) error {
	conn, err := c.live("cancel activity")
	if err != nil {
		return err
	}
	pid, err := strconv.ParseInt(id, 10, 32)
	if err != nil || pid <= 0 {
		return engine.Errorf(engine.KindNotFound, c.id, "cancel activity", "invalid backend ID")
	}
	query := "SELECT pg_cancel_backend(pid) FROM pg_stat_activity WHERE pid = $1 AND application_name <> 'queravue-monitor'"
	if terminate {
		query = "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE pid = $1 AND application_name <> 'queravue-monitor'"
	}
	var stopped bool
	if err := conn.QueryRow(ctx, query, int32(pid)).Scan(&stopped); err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return engine.Errorf(engine.KindNotFound, c.id, "cancel activity", "backend is no longer available")
		}
		return c.monitorError("cancel activity", "pg_signal_backend", err)
	}
	if !stopped {
		return engine.Errorf(engine.KindNotFound, c.id, "cancel activity", "backend is no longer available")
	}
	return nil
}

func (c *Conn) monitorError(op, grant string, err error) error {
	if err == nil {
		return nil
	}
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == "42501" {
		return &monitorutil.GrantError{Hint: grant}
	}
	conn, liveErr := c.live(op)
	if liveErr != nil || conn.IsClosed() {
		return &engine.Error{Kind: engine.KindConnectionLost, Engine: c.id, Op: op, Msg: "connection closed", Err: err}
	}
	return classify(c.id, op, err, c.secret)
}
