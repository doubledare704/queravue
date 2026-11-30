package mssql

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

const (
	queryStatsSourceName = "sys.dm_exec_query_stats"
	queryStoreSourceName = "Query Store"
	queryStoreEnableHint = "ALTER DATABASE CURRENT SET QUERY_STORE = ON;"
	microsPerMs          = 1000.0
)

const queryStatsTail = `
		SELECT CONVERT(varchar(34), qs.query_hash, 1),
		       MAX(SUBSTRING(st.text, qs.statement_start_offset/2 + 1,
		         CASE WHEN qs.statement_end_offset >= qs.statement_start_offset
		              THEN (qs.statement_end_offset - qs.statement_start_offset) / 2 + 1
		              ELSE LEN(st.text) END)),
		       COALESCE(DB_NAME(qs.dbid), ''),
		       SUM(qs.execution_count), SUM(qs.total_elapsed_time), MAX(qs.max_elapsed_time), SUM(qs.total_rows),
		       MIN(qs.creation_time), MAX(qs.last_execution_time)
		  FROM scoped qs
		 CROSS APPLY sys.dm_exec_sql_text(qs.sql_handle) st
		 WHERE qs.query_hash IS NOT NULL
		 GROUP BY qs.query_hash, qs.dbid
		 ORDER BY SUM(qs.total_elapsed_time) DESC
		OFFSET 0 ROWS FETCH NEXT 500 ROWS ONLY`

const planDatabase = `OUTER APPLY (SELECT TOP 1 CONVERT(int, pa.value) AS dbid
		                FROM sys.dm_exec_plan_attributes(s.plan_handle) pa WHERE pa.attribute = 'dbid') d`

// The busiest 2000 statements are scoped before the plan attributes are read.
const queryStatsAllDatabases = `
		WITH top_stats AS (
		  SELECT TOP (2000) * FROM sys.dm_exec_query_stats ORDER BY total_elapsed_time DESC
		), scoped AS (
		  SELECT s.*, d.dbid FROM top_stats s ` + planDatabase + `
		)` + queryStatsTail

// A database filter is applied before the cut, so a busy neighbour cannot push it out.
const queryStatsOneDatabase = `
		WITH scoped AS (
		  SELECT TOP (2000) s.*, d.dbid FROM sys.dm_exec_query_stats s ` + planDatabase + `
		   WHERE d.dbid = DB_ID(@p1) ORDER BY s.total_elapsed_time DESC
		)` + queryStatsTail

// SlowQuerySources reports the plan cache statistics and Query Store.
func (c *Conn) SlowQuerySources(ctx context.Context) ([]engine.SlowQuerySource, error) {
	return monitorutil.ProbeSources(ctx,
		monitorutil.SourceProbe{Kind: engine.SlowQueryStatementSummary, Name: queryStatsSourceName, Check: c.probeQueryStats},
		monitorutil.SourceProbe{Kind: engine.SlowQueryStatementSummary, Name: queryStoreSourceName, Check: c.probeQueryStore},
	)
}

func (c *Conn) probeQueryStats(ctx context.Context) error {
	conn, err := c.live("check query statistics")
	if err != nil {
		return err
	}
	_, err = conn.ExecContext(ctx, "SELECT TOP (0) query_hash FROM sys.dm_exec_query_stats")
	return c.monitorError(ctx, conn, "check query statistics", "", err)
}

func (c *Conn) probeQueryStore(ctx context.Context) error {
	conn, err := c.live("check Query Store")
	if err != nil {
		return err
	}
	return c.queryStoreAvailability(ctx, conn)
}

func (c *Conn) queryStoreAvailability(ctx context.Context, conn *sql.Conn) error {
	var state sql.NullString
	err := conn.QueryRowContext(ctx, "SELECT actual_state_desc FROM sys.database_query_store_options").Scan(&state)
	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return c.monitorError(ctx, conn, "check Query Store", "", err)
	}
	if !state.Valid || state.String == "OFF" || state.String == "ERROR" {
		return &monitorutil.UnavailableError{Message: "Query Store is off for this database", Hint: queryStoreEnableHint}
	}
	return nil
}

// ListSlowQueries reads the plan cache statistics and Query Store.
func (c *Conn) ListSlowQueries(ctx context.Context, req engine.SlowQueryRequest) ([]engine.SlowQuery, error) {
	return monitorutil.ReadSlowQueries(ctx, req,
		monitorutil.SlowQueryReader{Kind: engine.SlowQueryStatementSummary, Read: func(ctx context.Context) ([]engine.SlowQuery, error) {
			return c.readQueryStats(ctx, req.Database)
		}},
		monitorutil.SlowQueryReader{Kind: engine.SlowQueryStatementSummary, Read: c.readQueryStore},
	)
}

func (c *Conn) readQueryStats(ctx context.Context, database string) ([]engine.SlowQuery, error) {
	conn, err := c.live("read query statistics")
	if err != nil {
		return nil, err
	}
	query := queryStatsAllDatabases
	if database != "" {
		query = queryStatsOneDatabase
	}
	rows, err := conn.QueryContext(ctx, query, database)
	if err != nil {
		return nil, c.monitorError(ctx, conn, "read query statistics", "", err)
	}
	defer func() { _ = rows.Close() }()
	var out []engine.SlowQuery
	for rows.Next() {
		q, err := scanQueryStatsRow(rows, queryStatsSourceName)
		if err != nil {
			return nil, c.monitorError(ctx, conn, "read query statistics", "", err)
		}
		out = append(out, q)
	}
	return out, c.monitorError(ctx, conn, "read query statistics", "", rows.Err())
}

func (c *Conn) readQueryStore(ctx context.Context) ([]engine.SlowQuery, error) {
	conn, err := c.live("read Query Store")
	if err != nil {
		return nil, err
	}
	if err := c.queryStoreAvailability(ctx, conn); err != nil {
		return nil, err
	}
	rows, err := conn.QueryContext(ctx, `
		SELECT TOP (500) CONVERT(varchar(34), q.query_hash, 1), MAX(qt.query_sql_text), DB_NAME(),
		       SUM(rs.count_executions), SUM(rs.count_executions * rs.avg_duration), MAX(rs.max_duration), SUM(rs.count_executions * rs.avg_rowcount),
		       MIN(q.initial_compile_start_time), MAX(rs.last_execution_time)
		  FROM sys.query_store_query q
		  JOIN sys.query_store_query_text qt ON qt.query_text_id = q.query_text_id
		  JOIN sys.query_store_plan p ON p.query_id = q.query_id
		  JOIN sys.query_store_runtime_stats rs ON rs.plan_id = p.plan_id
		 WHERE q.query_hash IS NOT NULL
		 GROUP BY q.query_hash
		 ORDER BY SUM(rs.count_executions * rs.avg_duration) DESC`)
	if err != nil {
		return nil, c.monitorError(ctx, conn, "read Query Store", "", err)
	}
	defer func() { _ = rows.Close() }()
	var out []engine.SlowQuery
	for rows.Next() {
		q, err := scanQueryStatsRow(rows, queryStoreSourceName)
		if err != nil {
			return nil, c.monitorError(ctx, conn, "read Query Store", "", err)
		}
		out = append(out, q)
	}
	return out, c.monitorError(ctx, conn, "read Query Store", "", rows.Err())
}

func scanQueryStatsRow(rows *sql.Rows, sourceName string) (engine.SlowQuery, error) {
	var hash, text, database sql.NullString
	var calls, total, maxDuration, rowCount sql.NullFloat64
	var first, last sql.NullTime
	if err := rows.Scan(&hash, &text, &database, &calls, &total, &maxDuration, &rowCount, &first, &last); err != nil {
		return engine.SlowQuery{}, fmt.Errorf("scan query statistics: %w", err)
	}
	return queryStatsToSlowQuery(hash.String, strings.TrimSpace(text.String), database.String, calls, total, maxDuration, rowCount, first, last, sourceName), nil
}

func queryStatsToSlowQuery(hash, text, database string, calls, totalMicros, maxMicros, rowCount sql.NullFloat64, first, last sql.NullTime, sourceName string) engine.SlowQuery {
	q := engine.SlowQuery{Source: engine.SlowQueryStatementSummary, Fingerprint: hash, Text: text, Sample: text, Database: database,
		Details: []engine.StatEntry{{Key: "source", Label: "Source", Value: sourceName}}}
	if calls.Valid {
		n := uint64(max(calls.Float64, 0))
		q.Calls = &n
	}
	if totalMicros.Valid {
		ms := totalMicros.Float64 / microsPerMs
		q.TotalMs = &ms
		if calls.Valid && calls.Float64 > 0 {
			mean := ms / calls.Float64
			q.MeanMs = &mean
		}
	}
	if maxMicros.Valid {
		ms := maxMicros.Float64 / microsPerMs
		q.MaxMs = &ms
	}
	if rowCount.Valid {
		n := uint64(max(rowCount.Float64, 0))
		q.Rows = &n
	}
	if first.Valid {
		t := first.Time
		q.FirstSeen = &t
	}
	if last.Valid {
		t := last.Time
		q.LastSeen = &t
	}
	return q
}
