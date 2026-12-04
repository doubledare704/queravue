package postgres

import (
	"context"
	"errors"
	"time"

	"github.com/jackc/pgx/v5/pgconn"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

const (
	statementsSourceName    = "pg_stat_statements"
	runningSourceName       = "Running queries"
	statementRowLimit       = 500
	runningThreshold        = time.Second
	hiddenQueryText         = "<insufficient privilege>"
	statementsMissingHint   = "CREATE EXTENSION pg_stat_statements; (the module must also be in shared_preload_libraries)"
	statementsPreloadHint   = "Add pg_stat_statements to shared_preload_libraries in postgresql.conf, restart the server, then run CREATE EXTENSION pg_stat_statements;"
	statementsVersionHint   = "pg_stat_statements timings need PostgreSQL 13 or later"
	undefinedTable          = "42P01"
	undefinedColumn         = "42703"
	objectNotInPrerequisite = "55000"
)

// SlowQuerySources reports pg_stat_statements and long-running queries.
func (c *Conn) SlowQuerySources(ctx context.Context) ([]engine.SlowQuerySource, error) {
	return monitorutil.ProbeSources(ctx,
		monitorutil.SourceProbe{Kind: engine.SlowQueryStatementSummary, Name: statementsSourceName, Check: c.probeStatements},
		monitorutil.SourceProbe{Kind: engine.SlowQueryRunning, Name: runningSourceName, Check: c.probeRunning},
	)
}

func (c *Conn) probeStatements(ctx context.Context) error {
	conn, err := c.live("check statement statistics")
	if err != nil {
		return err
	}
	var member bool
	err = conn.QueryRow(ctx, "SELECT pg_has_role(current_user, 'pg_read_all_stats', 'member')").Scan(&member)
	if err != nil {
		return c.monitorError("check statement statistics", "pg_read_all_stats", err)
	}
	if _, err := conn.Exec(ctx, "SELECT total_exec_time FROM pg_stat_statements LIMIT 0"); err != nil {
		return c.statementsError(err)
	}
	if !member {
		return &monitorutil.GrantError{Hint: "pg_read_all_stats"}
	}
	return nil
}

func (c *Conn) probeRunning(ctx context.Context) error {
	conn, err := c.live("check running queries")
	if err != nil {
		return err
	}
	var member bool
	err = conn.QueryRow(ctx, "SELECT pg_has_role(current_user, 'pg_read_all_stats', 'member')").Scan(&member)
	if err != nil {
		return c.monitorError("check running queries", "pg_read_all_stats", err)
	}
	if !member {
		return &monitorutil.GrantError{Hint: "pg_read_all_stats"}
	}
	return nil
}

func (c *Conn) statementsError(err error) error {
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) {
		switch pgErr.Code {
		case undefinedTable:
			return &monitorutil.UnavailableError{Message: "pg_stat_statements is not installed", Hint: statementsMissingHint}
		case objectNotInPrerequisite:
			return &monitorutil.UnavailableError{Message: "pg_stat_statements is not loaded", Hint: statementsPreloadHint}
		case undefinedColumn:
			return &monitorutil.UnavailableError{Message: "pg_stat_statements is too old", Hint: statementsVersionHint}
		}
	}
	return c.monitorError("read statement statistics", "pg_read_all_stats", err)
}

// ListSlowQueries reads statement statistics and queries running past a threshold.
func (c *Conn) ListSlowQueries(ctx context.Context, req engine.SlowQueryRequest) ([]engine.SlowQuery, error) {
	return monitorutil.ReadSlowQueries(ctx, req,
		monitorutil.SlowQueryReader{Kind: engine.SlowQueryStatementSummary, Read: func(ctx context.Context) ([]engine.SlowQuery, error) {
			return c.readStatements(ctx, req.Database)
		}},
		monitorutil.SlowQueryReader{Kind: engine.SlowQueryRunning, Read: func(ctx context.Context) ([]engine.SlowQuery, error) {
			return c.readRunning(ctx, req.Database)
		}},
	)
}

func (c *Conn) readStatements(ctx context.Context, database string) ([]engine.SlowQuery, error) {
	conn, err := c.live("read statement statistics")
	if err != nil {
		return nil, err
	}
	rows, err := conn.Query(ctx, `
		SELECT coalesce(s.queryid::text, ''), coalesce(s.query, ''), s.calls, s.rows,
		       s.total_exec_time, s.mean_exec_time, s.max_exec_time,
		       coalesce(d.datname, ''), coalesce(r.rolname, '')
		  FROM pg_stat_statements s
		  LEFT JOIN pg_database d ON d.oid = s.dbid
		  LEFT JOIN pg_roles r ON r.oid = s.userid
		 WHERE $1 = '' OR d.datname = $1
		 ORDER BY s.total_exec_time DESC
		 LIMIT $2`, database, statementRowLimit)
	if err != nil {
		return nil, c.statementsError(err)
	}
	defer rows.Close()
	var out []engine.SlowQuery
	hidden := 0
	for rows.Next() {
		q := engine.SlowQuery{Source: engine.SlowQueryStatementSummary}
		var calls, count int64
		var total, mean, maxMs float64
		if err := rows.Scan(&q.Fingerprint, &q.Text, &calls, &count, &total, &mean, &maxMs, &q.Database, &q.User); err != nil {
			return nil, c.statementsError(err)
		}
		if q.Text == hiddenQueryText {
			hidden++
			continue
		}
		callsU, rowsU := uint64(max(calls, 0)), uint64(max(count, 0))
		q.Calls, q.Rows, q.TotalMs, q.MeanMs, q.MaxMs = &callsU, &rowsU, &total, &mean, &maxMs
		out = append(out, q)
	}
	if err := rows.Err(); err != nil {
		return nil, c.statementsError(err)
	}
	if len(out) == 0 && hidden > 0 {
		return nil, &monitorutil.GrantError{Hint: "pg_read_all_stats"}
	}
	return out, nil
}

func (c *Conn) readRunning(ctx context.Context, database string) ([]engine.SlowQuery, error) {
	conn, err := c.live("read running queries")
	if err != nil {
		return nil, err
	}
	rows, err := conn.Query(ctx, `
		SELECT pid::text, coalesce(to_jsonb(a)->>'query_id', ''), coalesce(query, ''),
		       coalesce(datname, ''), coalesce(usename, ''), query_start,
		       extract(epoch FROM clock_timestamp() - query_start) * 1000
		  FROM pg_stat_activity a
		 WHERE state = 'active' AND backend_type = 'client backend'
		   AND pid <> pg_backend_pid() AND application_name <> 'queravue-monitor'
		   AND clock_timestamp() - query_start > make_interval(secs => $1)
		   AND ($2 = '' OR datname = $2)
		 ORDER BY query_start
		 LIMIT $3`, runningThreshold.Seconds(), database, statementRowLimit)
	if err != nil {
		return nil, c.monitorError("read running queries", "pg_read_all_stats", err)
	}
	defer rows.Close()
	var out []engine.SlowQuery
	hidden := 0
	for rows.Next() {
		q := engine.SlowQuery{Source: engine.SlowQueryRunning}
		var pid string
		var started time.Time
		var elapsed float64
		if err := rows.Scan(&pid, &q.Fingerprint, &q.Text, &q.Database, &q.User, &started, &elapsed); err != nil {
			return nil, c.monitorError("read running queries", "pg_read_all_stats", err)
		}
		if q.Text == hiddenQueryText {
			hidden++
			continue
		}
		q.Sample = q.Text
		one := uint64(1)
		q.Calls, q.TotalMs, q.MeanMs, q.MaxMs, q.FirstSeen, q.LastSeen = &one, &elapsed, &elapsed, &elapsed, &started, &started
		q.Details = []engine.StatEntry{{Key: "pid", Label: "Backend PID", Value: pid}}
		out = append(out, q)
	}
	if err := rows.Err(); err != nil {
		return nil, c.monitorError("read running queries", "pg_read_all_stats", err)
	}
	if len(out) == 0 && hidden > 0 {
		return nil, &monitorutil.GrantError{Hint: "pg_read_all_stats"}
	}
	return out, nil
}
