package mysql

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strconv"
	"strings"
	"time"

	drv "github.com/go-sql-driver/mysql"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

// MetricCatalog includes InnoDB statistics when the server exposes them.
func (c *Conn) MetricCatalog() []engine.MetricDescriptor {
	return []engine.MetricDescriptor{
		monitorutil.Gauge(engine.MetricConnectionsActive, "Running threads", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Gauge(engine.MetricConnectionsOpen, "Open connections", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Gauge(engine.MetricConnectionsMax, "Connection limit", engine.MetricCount, engine.MetricGroupConnections),
		monitorutil.Counter(engine.MetricQueriesPerSec, "Client statements", engine.MetricGroupThroughput),
		monitorutil.Gauge(engine.MetricCacheHitRatio, "InnoDB buffer pool hit ratio", engine.MetricPercent, engine.MetricGroupCache),
		monitorutil.Gauge(engine.MetricReplicationLagSeconds, "Replica lag", engine.MetricSeconds, engine.MetricGroupReplication),
	}
}

// SampleMetrics keeps global status metrics available when replication status is restricted.
func (c *Conn) SampleMetrics(ctx context.Context) (engine.MetricSample, error) {
	conn, err := c.live("sample metrics")
	if err != nil {
		return engine.MetricSample{}, err
	}
	values := make(map[string]float64)
	statusErr := c.sampleGlobalStatus(ctx, conn, values)
	if monitorutil.IsNetwork(statusErr) {
		return engine.MetricSample{}, statusErr
	}
	var limit *float64
	limitErr := conn.QueryRowContext(ctx, "SELECT @@GLOBAL.max_connections").Scan(&limit)
	if limitErr == nil && limit != nil && *limit > 0 {
		monitorutil.Put(values, engine.MetricConnectionsMax, limit)
	}
	limitErr = c.monitorError("connection limit", "access to @@GLOBAL.max_connections", limitErr)
	if monitorutil.IsNetwork(limitErr) {
		return engine.MetricSample{}, limitErr
	}
	if c.variant == VariantTiDB {
		return engine.MetricSample{Values: values}, errors.Join(statusErr, limitErr, c.sampleTiDBConnections(ctx, conn, values))
	}
	lagErr := c.sampleReplicaLag(ctx, conn, values)
	return engine.MetricSample{Values: values}, errors.Join(statusErr, limitErr, lagErr)
}

func (c *Conn) sampleGlobalStatus(ctx context.Context, conn *sql.Conn, values map[string]float64) error {
	query := "SHOW GLOBAL STATUS WHERE Variable_name IN ('Threads_running', 'Threads_connected', 'Questions', 'Innodb_buffer_pool_read_requests', 'Innodb_buffer_pool_reads')"
	if c.variant == VariantTiDB {
		query = "SHOW GLOBAL STATUS"
	}
	rows, err := conn.QueryContext(ctx, query)
	if err != nil {
		return c.monitorError("global status", "access to SHOW GLOBAL STATUS", err)
	}
	defer func() { _ = rows.Close() }()
	var requests, reads *float64
	for rows.Next() {
		var name, text string
		if err := rows.Scan(&name, &text); err != nil {
			return c.monitorError("global status", "access to SHOW GLOBAL STATUS", err)
		}
		value, err := strconv.ParseFloat(text, 64)
		if err != nil {
			continue
		}
		switch strings.ToLower(name) {
		case "threads_running":
			values[engine.MetricConnectionsActive] = value
		case "threads_connected":
			values[engine.MetricConnectionsOpen] = value
		case "questions":
			values[engine.MetricQueriesPerSec] = value
		case "innodb_buffer_pool_read_requests":
			requests = &value
		case "innodb_buffer_pool_reads":
			reads = &value
		}
	}
	if requests != nil && reads != nil && *requests > 0 && *reads <= *requests {
		values[engine.MetricCacheHitRatio] = (*requests - *reads) / *requests
	}
	return c.monitorError("global status", "access to SHOW GLOBAL STATUS", rows.Err())
}

func (c *Conn) sampleTiDBConnections(ctx context.Context, conn *sql.Conn, values map[string]float64) error {
	if err := c.checkProcessGrant(ctx, conn); err != nil {
		return err
	}
	var open, active float64
	err := conn.QueryRowContext(ctx, `
		SELECT COUNT(*), COALESCE(SUM(CASE WHEN COMMAND <> 'Sleep' THEN 1 ELSE 0 END), 0)
		  FROM information_schema.PROCESSLIST WHERE ID <> CONNECTION_ID()`).Scan(&open, &active)
	if err != nil {
		return c.monitorError("connection statistics", "PROCESS", err)
	}
	values[engine.MetricConnectionsOpen], values[engine.MetricConnectionsActive] = open, active
	return nil
}

func (c *Conn) sampleReplicaLag(ctx context.Context, conn *sql.Conn, values map[string]float64) error {
	query, grant := "SHOW REPLICA STATUS", "REPLICATION CLIENT"
	if c.variant == VariantMariaDB {
		query, grant = "SHOW ALL SLAVES STATUS", "REPLICA MONITOR"
	}
	var lag *float64
	recordLag := func(row map[string]string) {
		value, err := strconv.ParseFloat(row["seconds_behind_source"], 64)
		if err != nil {
			value, err = strconv.ParseFloat(row["seconds_behind_master"], 64)
		}
		if err == nil && (lag == nil || value > *lag) {
			lag = &value
		}
	}
	err := readMonitorRows(ctx, conn, query, recordLag)
	var serverErr *drv.MySQLError
	if c.variant == VariantMySQL && errors.As(err, &serverErr) && serverErr.Number == 1064 {
		err = readMonitorRows(ctx, conn, "SHOW SLAVE STATUS", recordLag)
	}
	monitorutil.Put(values, engine.MetricReplicationLagSeconds, lag)
	return c.monitorError("replication statistics", grant, err)
}

// ListActivity reads full process text and excludes monitoring sessions when attributes are visible.
func (c *Conn) ListActivity(ctx context.Context, includeIdle bool) ([]engine.Activity, error) {
	conn, err := c.live("list activity")
	if err != nil {
		return nil, err
	}
	hidden := map[string]bool{strconv.FormatUint(c.connID, 10): true}
	if c.variant != VariantTiDB {
		err := readMonitorRows(ctx, conn, "SELECT PROCESSLIST_ID FROM performance_schema.session_connect_attrs WHERE ATTR_NAME = 'program_name' AND ATTR_VALUE = 'queravue-monitor'", func(row map[string]string) {
			hidden[row["processlist_id"]] = true
		})
		if monitorutil.IsNetwork(err) {
			return nil, err
		}
	}
	var activities []engine.Activity
	err = readMonitorRows(ctx, conn, "SHOW FULL PROCESSLIST", func(row map[string]string) {
		id, command := row["id"], row["command"]
		idle := strings.EqualFold(command, "sleep")
		if id == "" || hidden[id] || idle && !includeIdle {
			return
		}
		a := engine.Activity{ID: id, User: row["user"], Database: row["db"], Client: row["host"],
			State: row["state"], Query: row["info"], Cancellable: id != "0" && row["user"] != "system user"}
		if a.State == "" {
			a.State = command
		}
		if seconds, err := strconv.ParseFloat(row["time"], 64); err == nil && !idle {
			duration := time.Duration(seconds * float64(time.Second))
			at := time.Now().Add(-duration)
			a.Duration, a.StartedAt = &duration, &at
		}
		activities = append(activities, a)
	})
	if err == nil {
		return activities, c.checkProcessGrant(ctx, conn)
	}
	return activities, c.monitorError("list activity", "PROCESS", err)
}

func (c *Conn) checkProcessGrant(ctx context.Context, conn *sql.Conn) error {
	if c.variant != VariantTiDB {
		// SHOW PROCESSLIST otherwise silently limits the result to the current user.
		err := readMonitorRows(ctx, conn, "SELECT 1 FROM information_schema.INNODB_TRX LIMIT 0", func(map[string]string) {})
		return c.monitorError("check process visibility", "PROCESS", err)
	}
	granted := false
	err := readMonitorRows(ctx, conn, "SHOW GRANTS", func(row map[string]string) {
		for _, grant := range row {
			privileges, global := strings.CutPrefix(grant, "GRANT ")
			privileges, _, onAll := strings.Cut(privileges, " ON *.* ")
			if global && onAll && (privileges == "ALL PRIVILEGES" || hasProcessPrivilege(privileges)) {
				granted = true
			}
		}
	})
	if err != nil {
		return c.monitorError("check process visibility", "PROCESS", err)
	}
	if !granted {
		return &monitorutil.GrantError{Hint: "PROCESS"}
	}
	return nil
}

func hasProcessPrivilege(privileges string) bool {
	for privilege := range strings.SplitSeq(privileges, ",") {
		if strings.TrimSpace(privilege) == "PROCESS" {
			return true
		}
	}
	return false
}

func readMonitorRows(ctx context.Context, conn *sql.Conn, query string, visit func(map[string]string), args ...any) error {
	rows, err := conn.QueryContext(ctx, query, args...)
	if err != nil {
		return fmt.Errorf("query monitoring rows: %w", err)
	}
	defer func() { _ = rows.Close() }()
	columns, err := rows.Columns()
	if err != nil {
		return fmt.Errorf("read monitoring columns: %w", err)
	}
	values, destinations := make([]sql.NullString, len(columns)), make([]any, len(columns))
	for i := range columns {
		columns[i] = strings.ToLower(columns[i])
		destinations[i] = &values[i]
	}
	result := make(map[string]string, len(columns))
	for rows.Next() {
		if err := rows.Scan(destinations...); err != nil {
			return fmt.Errorf("scan monitoring row: %w", err)
		}
		clear(result)
		for i, column := range columns {
			if values[i].Valid {
				result[column] = values[i].String
			}
		}
		visit(result)
	}
	if err := rows.Err(); err != nil {
		return fmt.Errorf("read monitoring rows: %w", err)
	}
	return nil
}

// CancelActivity uses the validated server connection ID.
func (c *Conn) CancelActivity(ctx context.Context, id string, terminate bool) error {
	conn, err := c.live("cancel activity")
	if err != nil {
		return err
	}
	pid, err := strconv.ParseUint(id, 10, 64)
	if err != nil || pid == 0 || pid == c.connID {
		return engine.Errorf(engine.KindNotFound, c.id, "cancel activity", "invalid process ID")
	}
	query := "KILL QUERY "
	if terminate {
		query = "KILL "
	}
	_, err = conn.ExecContext(ctx, query+strconv.FormatUint(pid, 10))
	grant := "CONNECTION_ADMIN or SUPER"
	if c.variant == VariantMariaDB {
		grant = "CONNECTION ADMIN or SUPER"
	}
	return c.monitorError("cancel activity", grant, err)
}

func (c *Conn) monitorError(op, grant string, err error) error {
	if err == nil {
		return nil
	}
	var serverErr *drv.MySQLError
	if errors.As(err, &serverErr) {
		switch serverErr.Number {
		case 1044, 1095, 1142, 1227:
			return &monitorutil.GrantError{Hint: grant}
		case 1094:
			return engine.Errorf(engine.KindNotFound, c.id, op, "process is no longer available")
		case errConnKilled, errServerGoneAway, errServerLost:
			return &engine.Error{Kind: engine.KindConnectionLost, Engine: c.id, Op: op, Msg: "connection lost", Err: err}
		}
	}
	return classify(c.id, op, err, c.secret)
}
