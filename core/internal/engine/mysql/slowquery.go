package mysql

import (
	"context"
	"database/sql"
	"errors"
	"strconv"
	"time"

	drv "github.com/go-sql-driver/mysql"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/monitorutil"
)

const (
	digestSourceName   = "performance_schema digest summary"
	digestRowLimit     = 500
	picosecondsPerMs   = 1e9
	performanceSchema  = "Set performance_schema=ON in the server configuration and restart the server"
	digestSummaryTable = "performance_schema.events_statements_summary_by_digest"
	errNoSuchTable     = 1146
)

// SlowQuerySources reports the statement digest summary.
func (c *Conn) SlowQuerySources(ctx context.Context) ([]engine.SlowQuerySource, error) {
	return monitorutil.ProbeSources(ctx, monitorutil.SourceProbe{
		Kind: engine.SlowQueryStatementSummary, Name: digestSourceName, Check: c.probeDigests,
	})
}

func (c *Conn) probeDigests(ctx context.Context) error {
	conn, err := c.live("check statement digests")
	if err != nil {
		return err
	}
	return c.digestAvailability(ctx, conn)
}

func (c *Conn) digestAvailability(ctx context.Context, conn *sql.Conn) error {
	var enabled string
	err := conn.QueryRowContext(ctx, "SELECT @@GLOBAL.performance_schema").Scan(&enabled)
	if err != nil {
		return c.monitorError("check performance_schema", "SELECT on performance_schema", err)
	}
	if enabled != "1" {
		return &monitorutil.UnavailableError{Message: "performance_schema is off", Hint: performanceSchema}
	}
	_, err = conn.ExecContext(ctx, "SELECT 1 FROM "+digestSummaryTable+" LIMIT 0")
	return c.digestError(err)
}

func (c *Conn) digestError(err error) error {
	if err == nil {
		return nil
	}
	var serverErr *drv.MySQLError
	if errors.As(err, &serverErr) && serverErr.Number == errNoSuchTable {
		return &monitorutil.UnavailableError{Message: "the statement digest summary is missing", Hint: performanceSchema}
	}
	return c.monitorError("read statement digests", "SELECT on performance_schema", err)
}

// ListSlowQueries reads the statement digest summary.
func (c *Conn) ListSlowQueries(ctx context.Context, req engine.SlowQueryRequest) ([]engine.SlowQuery, error) {
	return monitorutil.ReadSlowQueries(ctx, req, monitorutil.SlowQueryReader{
		Kind: engine.SlowQueryStatementSummary,
		Read: func(ctx context.Context) ([]engine.SlowQuery, error) { return c.readDigests(ctx, req.Database) },
	})
}

func (c *Conn) readDigests(ctx context.Context, database string) ([]engine.SlowQuery, error) {
	conn, err := c.live("read statement digests")
	if err != nil {
		return nil, err
	}
	if err := c.digestAvailability(ctx, conn); err != nil {
		return nil, err
	}
	sampleColumn := "NULL"
	hasSample := false
	err = readMonitorRows(ctx, conn, `SELECT 1 FROM information_schema.COLUMNS
		WHERE TABLE_SCHEMA = 'performance_schema' AND TABLE_NAME = 'events_statements_summary_by_digest' AND COLUMN_NAME = 'QUERY_SAMPLE_TEXT'`,
		func(map[string]string) { hasSample = true })
	if err != nil {
		return nil, c.digestError(err)
	}
	if hasSample {
		sampleColumn = "QUERY_SAMPLE_TEXT"
	}
	var out []engine.SlowQuery
	err = readMonitorRows(ctx, conn, `
		SELECT DIGEST, DIGEST_TEXT, SCHEMA_NAME, COUNT_STAR, SUM_TIMER_WAIT, AVG_TIMER_WAIT, MAX_TIMER_WAIT,
		       SUM_ROWS_SENT, SUM_ROWS_AFFECTED, UNIX_TIMESTAMP(FIRST_SEEN) AS first_seen, UNIX_TIMESTAMP(LAST_SEEN) AS last_seen,
		       `+sampleColumn+` AS sample
		  FROM `+digestSummaryTable+`
		 WHERE DIGEST_TEXT IS NOT NULL AND (? = '' OR SCHEMA_NAME = ?)
		 ORDER BY SUM_TIMER_WAIT DESC
		 LIMIT `+strconv.Itoa(digestRowLimit), func(row map[string]string) {
		out = append(out, digestToSlowQuery(row))
	}, database, database)
	if err != nil {
		return nil, c.digestError(err)
	}
	return out, nil
}

func digestToSlowQuery(row map[string]string) engine.SlowQuery {
	q := engine.SlowQuery{Source: engine.SlowQueryStatementSummary, Fingerprint: row["digest"], Text: row["digest_text"],
		Database: row["schema_name"], Sample: row["sample"]}
	q.Calls = parseUint(row["count_star"])
	q.TotalMs = picosecondsToMs(row["sum_timer_wait"])
	q.MeanMs = picosecondsToMs(row["avg_timer_wait"])
	q.MaxMs = picosecondsToMs(row["max_timer_wait"])
	sent, affected := parseUint(row["sum_rows_sent"]), parseUint(row["sum_rows_affected"])
	if sent != nil || affected != nil {
		total := uint64(0)
		if sent != nil {
			total += *sent
		}
		if affected != nil {
			total += *affected
		}
		q.Rows = &total
	}
	q.FirstSeen, q.LastSeen = parseUnixSeconds(row["first_seen"]), parseUnixSeconds(row["last_seen"])
	return q
}

func parseUint(text string) *uint64 {
	v, err := strconv.ParseUint(text, 10, 64)
	if err != nil {
		return nil
	}
	return &v
}

func picosecondsToMs(text string) *float64 {
	v, err := strconv.ParseFloat(text, 64)
	if err != nil {
		return nil
	}
	ms := v / picosecondsPerMs
	return &ms
}

func parseUnixSeconds(text string) *time.Time {
	v, err := strconv.ParseFloat(text, 64)
	if err != nil {
		return nil
	}
	t := time.UnixMilli(int64(v * 1000))
	return &t
}
