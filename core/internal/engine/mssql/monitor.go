package mssql

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"

	mssqldb "github.com/microsoft/go-mssqldb"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

const (
	batchesPerSec        = "mssql.batches_per_sec"
	perSecondCounter     = 272696320
	bulkPerSecondCounter = 272696576
)

// MetricCatalog describes SQL Server counters and session gauges.
func (c *Conn) MetricCatalog() []engine.MetricDescriptor {
	return []engine.MetricDescriptor{
		monitorutil.Gauge(engine.MetricConnectionsActive, "Active user sessions", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Gauge(engine.MetricConnectionsOpen, "User connections", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Gauge(engine.MetricConnectionsMax, "Connection limit", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Counter(batchesPerSec, "Batch requests", engine.MetricGroupThroughput),
		monitorutil.Gauge(engine.MetricCacheHitRatio, "Buffer cache hit ratio", engine.MetricPercent, engine.MetricGroupCache),
		monitorutil.Gauge(engine.MetricMemoryUsedBytes, "Total server memory", engine.MetricBytes, engine.MetricGroupMemory),
	}
}

// SampleMetrics treats cumulative batch counts as raw counters.
func (c *Conn) SampleMetrics(ctx context.Context) (engine.MetricSample, error) {
	conn, err := c.live("sample metrics")
	if err != nil {
		return engine.MetricSample{}, err
	}
	values := make(map[string]float64)
	var active, limit *float64
	err = conn.QueryRowContext(ctx, `
		SELECT CASE WHEN (CONVERT(int, SERVERPROPERTY('ProductMajorVersion')) < 16
		                   AND HAS_PERMS_BY_NAME(NULL, NULL, 'VIEW SERVER STATE') = 1)
		              OR HAS_PERMS_BY_NAME(NULL, NULL, 'VIEW SERVER PERFORMANCE STATE') = 1
		       THEN CONVERT(float, count(DISTINCT r.session_id)) END, CONVERT(float, @@MAX_CONNECTIONS)
		  FROM sys.dm_exec_requests r JOIN sys.dm_exec_sessions s ON r.session_id = s.session_id
		 WHERE s.is_user_process = 1 AND COALESCE(s.program_name, '') <> 'queravue-monitor'`).
		Scan(&active, &limit)
	if err == nil {
		monitorutil.Put(values, engine.MetricConnectionsActive, active)
		monitorutil.Put(values, engine.MetricConnectionsMax, limit)
	}
	sessionsErr := c.monitorError(ctx, conn, "session metrics", "", err)
	if monitorutil.IsNetwork(sessionsErr) {
		return engine.MetricSample{}, sessionsErr
	}
	counterErr := c.sampleCounters(ctx, conn, values)
	return engine.MetricSample{Values: values}, errors.Join(sessionsErr, counterErr)
}

func (c *Conn) sampleCounters(ctx context.Context, conn *sql.Conn, values map[string]float64) error {
	rows, err := conn.QueryContext(ctx, `
		SELECT RTRIM(counter_name), cntr_type, cntr_value FROM sys.dm_os_performance_counters
		 WHERE (RTRIM(object_name) LIKE '%:General Statistics' AND counter_name = 'User Connections')
		    OR (RTRIM(object_name) LIKE '%:SQL Statistics' AND counter_name = 'Batch Requests/sec')
		    OR (RTRIM(object_name) LIKE '%:Buffer Manager' AND counter_name IN ('Buffer cache hit ratio', 'Buffer cache hit ratio base'))
		    OR (RTRIM(object_name) LIKE '%:Memory Manager' AND counter_name = 'Total Server Memory (KB)')`)
	if err != nil {
		return c.monitorError(ctx, conn, "performance counters", "", err)
	}
	defer func() { _ = rows.Close() }()
	var hit, base *float64
	for rows.Next() {
		var name string
		var kind, count int64
		if err := rows.Scan(&name, &kind, &count); err != nil {
			return c.monitorError(ctx, conn, "performance counters", "", err)
		}
		value := float64(count)
		switch name {
		case "User Connections":
			values[engine.MetricConnectionsOpen] = value
		case "Batch Requests/sec":
			if kind == perSecondCounter || kind == bulkPerSecondCounter {
				values[batchesPerSec] = value
			}
		case "Buffer cache hit ratio":
			hit = &value
		case "Buffer cache hit ratio base":
			base = &value
		case "Total Server Memory (KB)":
			values[engine.MetricMemoryUsedBytes] = value * 1024
		}
	}
	if hit != nil && base != nil && *base > 0 && *hit <= *base {
		values[engine.MetricCacheHitRatio] = *hit / *base
	}
	return c.monitorError(ctx, conn, "performance counters", "", rows.Err())
}

// ListActivity reports the current statement within the executing batch.
func (c *Conn) ListActivity(ctx context.Context, includeIdle bool) ([]engine.Activity, error) {
	conn, err := c.live("list activity")
	if err != nil {
		return nil, err
	}
	grant, err := c.activityGrant(ctx, conn)
	if err != nil {
		return nil, c.monitorError(ctx, conn, "check activity permissions", "", err)
	}
	rows, err := conn.QueryContext(ctx, `
		SELECT s.session_id, s.login_name, COALESCE(DB_NAME(r.database_id), DB_NAME(s.database_id), ''),
		       COALESCE(NULLIF(s.program_name, ''), s.host_name, ''), COALESCE(r.status, s.status),
		       COALESCE(SUBSTRING(q.text, r.statement_start_offset/2 + 1,
		         CASE
		           WHEN r.statement_end_offset >= r.statement_start_offset
		             THEN (r.statement_end_offset - r.statement_start_offset) / 2 + 1
		           WHEN DATALENGTH(q.text) >= r.statement_start_offset
		             THEN (DATALENGTH(q.text) - r.statement_start_offset) / 2 + 1
		           ELSE 0
		         END), ''),
		       r.total_elapsed_time, COALESCE(r.wait_type, '')
		  FROM sys.dm_exec_sessions s LEFT JOIN sys.dm_exec_requests r ON r.session_id = s.session_id
		 OUTER APPLY sys.dm_exec_sql_text(r.sql_handle) q
		 WHERE s.is_user_process = 1 AND s.session_id <> @@SPID
		   AND COALESCE(s.program_name, '') <> 'queravue-monitor'
		   AND (@p1 = 1 OR r.session_id IS NOT NULL)`, includeIdle)
	if err != nil {
		return nil, c.monitorError(ctx, conn, "list activity", grant, err)
	}
	defer func() { _ = rows.Close() }()
	var activities []engine.Activity
	for rows.Next() {
		var a engine.Activity
		var id int64
		var elapsed sql.NullInt64
		if err := rows.Scan(&id, &a.User, &a.Database, &a.Client, &a.State, &a.Query, &elapsed, &a.Wait); err != nil {
			return nil, c.monitorError(ctx, conn, "list activity", grant, err)
		}
		a.ID, a.Cancellable = strconv.FormatInt(id, 10), true
		if elapsed.Valid {
			duration := time.Duration(elapsed.Int64) * time.Millisecond
			started := time.Now().Add(-duration)
			a.Duration, a.StartedAt = &duration, &started
		}
		activities = append(activities, a)
	}
	err = c.monitorError(ctx, conn, "list activity", grant, rows.Err())
	if grant != "" && err == nil {
		err = &monitorutil.GrantError{Hint: grant}
	}
	return activities, err
}

func (c *Conn) activityGrant(ctx context.Context, conn *sql.Conn) (string, error) {
	var grant string
	err := conn.QueryRowContext(ctx, `
		SELECT CASE
		  WHEN CONVERT(int, SERVERPROPERTY('ProductMajorVersion')) >= 16
		    THEN CASE WHEN HAS_PERMS_BY_NAME(NULL, NULL, 'VIEW SERVER PERFORMANCE STATE') = 1 THEN '' ELSE 'VIEW SERVER PERFORMANCE STATE' END
		  ELSE CASE WHEN HAS_PERMS_BY_NAME(NULL, NULL, 'VIEW SERVER STATE') = 1 THEN '' ELSE 'VIEW SERVER STATE' END
		END`).Scan(&grant)
	if err != nil {
		return "", fmt.Errorf("check server activity grant: %w", err)
	}
	return grant, nil
}

// CancelActivity requires termination because KILL ends the whole session.
func (c *Conn) CancelActivity(ctx context.Context, id string, terminate bool) error {
	if !terminate {
		return engine.Errorf(engine.KindUnsupported, ID, "cancel activity", "SQL Server requires session termination")
	}
	conn, err := c.live("cancel activity")
	if err != nil {
		return err
	}
	spid, err := strconv.ParseUint(id, 10, 16)
	if err != nil || spid == 0 {
		return engine.Errorf(engine.KindNotFound, ID, "cancel activity", "invalid session ID")
	}
	const op = "cancel activity"
	const grant = "ALTER ANY CONNECTION"
	var ownSPID uint64
	if err := conn.QueryRowContext(ctx, "SELECT @@SPID").Scan(&ownSPID); err != nil {
		return c.monitorError(ctx, conn, op, grant, err)
	}
	if spid == ownSPID {
		return monitorSessionTerminationError()
	}
	_, err = conn.ExecContext(ctx, "KILL "+strconv.FormatUint(spid, 10))
	return c.monitorError(ctx, conn, op, grant, err)
}

func (c *Conn) monitorError(ctx context.Context, conn *sql.Conn, op, grant string, err error) error {
	if err == nil {
		return nil
	}
	var serverErr mssqldb.Error
	if errors.As(err, &serverErr) {
		switch serverErr.Number {
		case 229, 297, 300, 6102:
			if grant == "" {
				if strings.Contains(serverErr.Message, "VIEW SERVER PERFORMANCE STATE") {
					grant = "VIEW SERVER PERFORMANCE STATE"
				} else {
					grant, _ = c.activityGrant(ctx, conn)
					if grant == "" {
						grant = "VIEW SERVER STATE"
					}
				}
			}
			return &monitorutil.GrantError{Hint: grant}
		case 6104:
			return monitorSessionTerminationError()
		case 6101, 6106:
			return engine.Errorf(engine.KindNotFound, ID, op, "session is no longer available")
		}
	}
	return classify(ID, op, err, c.secret)
}

func monitorSessionTerminationError() error {
	return engine.Errorf(engine.KindUnsupported, ID, "cancel activity", "SQL Server cannot terminate the monitoring session")
}
