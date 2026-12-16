package mysql

import (
	"context"
	"database/sql"
	"errors"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strings"
	"time"

	drv "github.com/go-sql-driver/mysql"

	"github.com/doubledare704/queravue/core/internal/crashreport"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

var _ engine.Explainer = (*Conn)(nil)

const (
	rolledBackWarning   = "The statement ran inside a transaction that was rolled back, so its changes were not kept."
	singleTableWarning  = "MySQL cannot measure a single-table UPDATE or DELETE, so this is the estimated plan."
	rollbackTimeout     = 10 * time.Second
	maxStatementNames   = 5000
	notExecutableMarker = "<not executable by iterator executor>"
)

// ExplainOptions implements engine.Explainer.
func (c *Conn) ExplainOptions() engine.ExplainOptions {
	return engine.ExplainOptions{Modes: []engine.ExplainMode{engine.ExplainEstimate, engine.ExplainAnalyze}, AnalyzeWrites: true}
}

// Explain implements engine.Explainer. ANALYZE of a write runs inside a
// transaction that is always rolled back.
func (c *Conn) Explain(ctx context.Context, req engine.ExplainRequest) (plan engine.Plan, err error) {
	defer func() {
		if r := recover(); r != nil {
			slog.Error("mysql: explain panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			crashreport.Record("mysql: explain panic", r)
			err = &engine.Error{Kind: engine.KindUnknown, Engine: c.id, Op: "explain", Msg: "internal error while reading the plan"}
		}
	}()
	if req.SQL == nil {
		return engine.Plan{}, engine.Errorf(engine.KindUnsupported, c.id, "explain", "only SQL statements can be explained")
	}
	conn, err := c.live("explain")
	if err != nil {
		return engine.Plan{}, err
	}
	stmt := strings.TrimSpace(req.SQL.Text)
	write := explain.ClassifySQL(sqlsplit.MySQL, stmt) != explain.ClassRead
	analyze := req.Mode == engine.ExplainAnalyze

	err = c.runInterruptible(ctx, func(qctx context.Context) error {
		if err := c.requireDatabase(qctx, conn, req.SQL.Database); err != nil {
			return err
		}
		var runErr error
		plan, runErr = c.explainStatement(qctx, conn, stmt, analyze, write)
		return runErr
	})
	if err != nil {
		return engine.Plan{}, err
	}
	if plan.Mode == 0 {
		plan.Mode = req.Mode
	}
	if plan.Mode == engine.ExplainAnalyze && write {
		plan.Warnings = append(plan.Warnings, rolledBackWarning)
	}
	return plan, nil
}

func (c *Conn) requireDatabase(ctx context.Context, conn *sql.Conn, want string) error {
	if want == "" {
		return nil
	}
	var current sql.NullString
	if err := conn.QueryRowContext(ctx, "SELECT DATABASE()").Scan(&current); err != nil {
		return c.execError(ctx, err)
	}
	if current.String != want {
		return engine.Errorf(engine.KindUnsupported, c.id, "explain", "explain runs in the session's database %q", current.String)
	}
	return nil
}

func (c *Conn) explainStatement(ctx context.Context, conn *sql.Conn, stmt string, analyze, write bool) (engine.Plan, error) {
	if !analyze || !write {
		return c.readPlan(ctx, conn, stmt, analyze)
	}
	if err := c.requireRollback(ctx, conn, stmt); err != nil {
		return engine.Plan{}, err
	}
	if _, err := conn.ExecContext(ctx, "START TRANSACTION"); err != nil {
		return engine.Plan{}, c.execError(ctx, err)
	}
	defer func() {
		rctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), rollbackTimeout)
		defer cancel()
		_, _ = conn.ExecContext(rctx, "ROLLBACK")
	}()
	return c.readPlan(ctx, conn, stmt, true)
}

func (c *Conn) readPlan(ctx context.Context, conn *sql.Conn, stmt string, analyze bool) (engine.Plan, error) {
	switch c.variant {
	case VariantMariaDB:
		return c.mariaPlan(ctx, conn, stmt, analyze)
	case VariantTiDB:
		return c.tidbPlan(ctx, conn, stmt, analyze)
	default:
		return c.mysqlPlan(ctx, conn, stmt, analyze)
	}
}

func (c *Conn) queryText(ctx context.Context, conn *sql.Conn, query string) (string, error) {
	rows, err := conn.QueryContext(ctx, query)
	if err != nil {
		return "", c.execError(ctx, err)
	}
	defer func() { _ = rows.Close() }()
	var lines []string
	for rows.Next() {
		var line sql.NullString
		if err := rows.Scan(&line); err != nil {
			return "", c.execError(ctx, err)
		}
		lines = append(lines, line.String)
	}
	if err := rows.Err(); err != nil {
		return "", c.execError(ctx, err)
	}
	return strings.Join(lines, "\n"), nil
}

func (c *Conn) readError(msg string, err error) error {
	return &engine.Error{Kind: engine.KindServer, Engine: c.id, Op: "explain", Msg: "the plan could not be read: " + msg, Err: err}
}

// requireRollback refuses a write that may touch a table that cannot be rolled
// back, and a write on a session that is already inside a transaction, which
// START TRANSACTION would commit. Plans print aliases and temporary tables
// instead of table names, so the check looks up every name the statement
// uses; a column that shares a name with a MyISAM table only makes it refuse.
func (c *Conn) requireRollback(ctx context.Context, conn *sql.Conn, stmt string) error {
	if err := c.requireNoOpenTransaction(ctx, conn); err != nil {
		return err
	}
	if c.variant == VariantTiDB {
		return nil
	}
	names := statementNames(stmt)
	if len(names) > maxStatementNames {
		return engine.Errorf(engine.KindUnsupported, c.id, "explain", "the statement is too large to check its tables for rollback; use the estimated plan")
	}
	if len(names) == 0 {
		return engine.Errorf(engine.KindUnsupported, c.id, "explain", "the tables this statement writes could not be identified, so it cannot be analysed safely")
	}
	//nolint:gosec // only "?" placeholders are spliced in
	query := "SELECT TABLE_NAME, ENGINE FROM information_schema.TABLES WHERE TABLE_SCHEMA NOT IN ('information_schema', 'performance_schema', 'mysql', 'sys') AND TABLE_NAME IN (?" + strings.Repeat(", ?", len(names)-1) + ")"
	args := make([]any, len(names))
	for i, n := range names {
		args[i] = n
	}
	rows, err := conn.QueryContext(ctx, query, args...)
	if err != nil {
		return c.execError(ctx, err)
	}
	defer func() { _ = rows.Close() }()
	found := false
	for rows.Next() {
		var name string
		var storage sql.NullString
		if err := rows.Scan(&name, &storage); err != nil {
			return c.execError(ctx, err)
		}
		found = true
		if !storage.Valid {
			return engine.Errorf(engine.KindUnsupported, c.id, "explain", "%s is a view, whose base tables may not roll back; use the estimated plan", name)
		}
		if !strings.EqualFold(storage.String, "InnoDB") && !strings.EqualFold(storage.String, "XtraDB") {
			return engine.Errorf(engine.KindUnsupported, c.id, "explain", "table %s uses the %s storage engine, which cannot roll back; use the estimated plan", name, storage.String)
		}
	}
	if err := rows.Err(); err != nil {
		return c.execError(ctx, err)
	}
	if !found {
		return engine.Errorf(engine.KindUnsupported, c.id, "explain", "the tables this statement writes could not be identified, so it cannot be analysed safely")
	}
	return nil
}

func statementNames(stmt string) []string {
	var out []string
	seen := map[string]bool{}
	for _, t := range sqlsplit.Tokenize(sqlsplit.MySQL, stmt) {
		name := t.Text(stmt)
		switch t.Kind {
		case sqlsplit.TokenQuotedIdent:
			name = strings.ReplaceAll(strings.Trim(name, "`\""), "``", "`")
		case sqlsplit.TokenWord:
		default:
			continue
		}
		if name != "" && !seen[name] {
			seen[name] = true
			out = append(out, name)
		}
	}
	return out
}

func (c *Conn) requireNoOpenTransaction(ctx context.Context, conn *sql.Conn) error {
	open, err := c.transactionOpen(ctx, conn)
	if err != nil {
		return err
	}
	if open {
		return engine.Errorf(engine.KindUnsupported, c.id, "explain", "a transaction is open on this connection; commit or roll it back before analysing a statement that writes")
	}
	return nil
}

func (c *Conn) transactionOpen(ctx context.Context, conn *sql.Conn) (bool, error) {
	var autocommit int
	if err := conn.QueryRowContext(ctx, "SELECT @@autocommit").Scan(&autocommit); err != nil {
		return false, c.execError(ctx, err)
	}
	if autocommit == 0 {
		return true, nil
	}
	var count int64
	var err error
	switch c.variant {
	case VariantMariaDB:
		err = conn.QueryRowContext(ctx, "SELECT @@in_transaction").Scan(&count)
	case VariantTiDB:
		err = conn.QueryRowContext(ctx, "SELECT @@tidb_current_ts").Scan(&count)
	default:
		var open bool
		open, err = savepointSurvives(ctx, conn)
		if open {
			count = 1
		}
	}
	if err != nil {
		return false, c.execError(ctx, err)
	}
	return count != 0, nil
}

// Outside a transaction a savepoint ends with its own statement, so rolling
// back to it fails (1305); unlike information_schema.innodb_trx this needs no
// PROCESS privilege.
func savepointSurvives(ctx context.Context, conn *sql.Conn) (bool, error) {
	if _, err := conn.ExecContext(ctx, "SAVEPOINT queravue_tx_probe"); err != nil {
		return false, fmt.Errorf("mysql: transaction probe: %w", err)
	}
	_, err := conn.ExecContext(ctx, "ROLLBACK TO SAVEPOINT queravue_tx_probe")
	if me, ok := errors.AsType[*drv.MySQLError](err); ok && me.Number == 1305 {
		return false, nil
	}
	if err == nil {
		_, err = conn.ExecContext(ctx, "RELEASE SAVEPOINT queravue_tx_probe")
	}
	if err != nil {
		return false, fmt.Errorf("mysql: transaction probe: %w", err)
	}
	return true, nil
}

func (c *Conn) runInterruptible(ctx context.Context, fn func(qctx context.Context) error) error {
	cancelled, err := c.runWithCancel(ctx, c.connID, "explain", func(qctx context.Context, _ func()) error {
		return fn(qctx)
	})
	if cancelled && err == nil {
		return &engine.Error{Kind: engine.KindCanceled, Engine: c.id, Op: "explain", Msg: "explain cancelled"}
	}
	return err
}
