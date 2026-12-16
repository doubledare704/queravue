package mssql

import (
	"context"
	"database/sql"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

var _ engine.Explainer = (*Conn)(nil)

const (
	rolledBackWarning = "The statement ran inside a transaction that was rolled back, so its changes were not kept."
	restoreTimeout    = 10 * time.Second
	showplanColumn    = "Microsoft SQL Server 2005 XML Showplan"
)

// ExplainOptions implements engine.Explainer.
func (c *Conn) ExplainOptions() engine.ExplainOptions {
	return engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze}, AnalyzeWrites: true}
}

// Explain implements engine.Explainer. The session settings it turns on are
// always turned off again, and ANALYZE of a write runs inside a transaction
// that is always rolled back.
func (c *Conn) Explain(ctx context.Context, req engine.ExplainRequest) (plan engine.Plan, err error) {
	defer func() {
		if r := recover(); r != nil {
			slog.Error("mssql: explain panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			crashreport.Record("mssql: explain panic", r)
			err = &engine.Error{Kind: engine.KindUnknown, Engine: ID, Op: "explain", Msg: "internal error while reading the plan"}
		}
	}()
	if req.SQL == nil {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, ID, "explain", "only SQL statements can be explained")
	}
	conn, err := c.live("explain")
	if err != nil {
		return engine.Plan{}, err
	}
	if err := c.requireDatabase(ctx, conn, req.SQL.Database); err != nil {
		return engine.Plan{}, err
	}
	stmt := strings.TrimSpace(req.SQL.Text)
	write := explain.ClassifySQL(sqlsplit.MSSQL, stmt) != explain.ClassRead

	var xml string
	if req.Mode == engine.ExplainAnalyze {
		xml, err = c.measuredShowplan(ctx, conn, stmt, write)
	} else {
		xml, err = c.estimatedShowplan(ctx, conn, stmt)
	}
	if err != nil {
		return engine.Plan{}, err
	}
	plan, err = parseShowplan(xml)
	if err != nil {
		return engine.Plan{}, &engine.Error{Kind: engine.KindServer, Engine: ID, Op: "explain", Msg: "the plan could not be read: " + err.Error(), Err: err}
	}
	plan.Mode = req.Mode
	if req.Mode == engine.ExplainAnalyze && write {
		plan.Warnings = append(plan.Warnings, rolledBackWarning)
	}
	return plan, nil
}

func (c *Conn) requireDatabase(ctx context.Context, conn *sql.Conn, want string) error {
	if want == "" {
		return nil
	}
	var current string
	if err := conn.QueryRowContext(ctx, "SELECT DB_NAME()").Scan(&current); err != nil {
		return c.execError(ctx, err)
	}
	if !strings.EqualFold(current, want) {
		return engine.Errorf(engine.KindUnsupported, ID, "explain", "explain runs in the session's database %q", current)
	}
	return nil
}

func (c *Conn) estimatedShowplan(ctx context.Context, conn *sql.Conn, stmt string) (string, error) {
	restore, err := c.setOn(ctx, conn, "SHOWPLAN_XML")
	if err != nil {
		return "", err
	}
	defer restore()
	return c.readShowplan(ctx, conn, stmt)
}

func (c *Conn) measuredShowplan(ctx context.Context, conn *sql.Conn, stmt string, write bool) (string, error) {
	if write {
		var open int
		if err := conn.QueryRowContext(ctx, "SELECT @@TRANCOUNT").Scan(&open); err != nil {
			return "", c.execError(ctx, err)
		}
		if open > 0 {
			return "", engine.Errorf(engine.KindUnsupported, ID, "explain", "a transaction is open on this connection; commit or roll it back before analysing a statement that writes")
		}
		if _, err := conn.ExecContext(ctx, "BEGIN TRANSACTION"); err != nil {
			return "", c.execError(ctx, err)
		}
		defer func() {
			rctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), restoreTimeout)
			defer cancel()
			_, _ = conn.ExecContext(rctx, "IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION")
		}()
	}
	restore, err := c.setOn(ctx, conn, "STATISTICS XML")
	if err != nil {
		return "", err
	}
	defer restore()
	return c.readShowplan(ctx, conn, stmt)
}

// setOn turns a session option on and returns the func that turns it off. A
// SHOWPLAN option left on would stop every later statement from running.
func (c *Conn) setOn(ctx context.Context, conn *sql.Conn, option string) (restore func(), err error) {
	restore = func() {
		rctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), restoreTimeout)
		defer cancel()
		_, _ = conn.ExecContext(rctx, "SET "+option+" OFF")
	}
	if _, err := conn.ExecContext(ctx, "SET "+option+" ON"); err != nil {
		restore()
		return nil, c.execError(ctx, err)
	}
	return restore, nil
}

// readShowplan runs stmt and returns the XML plan, which arrives as a result
// set of its own after the statement's rows.
func (c *Conn) readShowplan(ctx context.Context, conn *sql.Conn, stmt string) (string, error) {
	rows, err := conn.QueryContext(ctx, stmt)
	if err != nil {
		return "", c.execError(ctx, err)
	}
	defer func() { _ = rows.Close() }()
	for {
		cols, err := rows.Columns()
		if err != nil {
			return "", c.execError(ctx, err)
		}
		isPlan := len(cols) == 1 && cols[0] == showplanColumn
		for rows.Next() {
			if !isPlan {
				continue
			}
			var xml string
			if err := rows.Scan(&xml); err != nil {
				return "", c.execError(ctx, err)
			}
			return xml, nil
		}
		if err := rows.Err(); err != nil {
			return "", c.execError(ctx, err)
		}
		if !rows.NextResultSet() {
			break
		}
	}
	if err := rows.Err(); err != nil {
		return "", c.execError(ctx, err)
	}
	return "", engine.Errorf(engine.KindServer, ID, "explain", "the server returned no plan")
}
