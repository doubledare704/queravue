package mysql

import (
	"context"
	"database/sql"
	"fmt"
	"log/slog"
	"runtime/debug"
	"strings"
	"sync"
	"time"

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
	var autocommit int
	if err := conn.QueryRowContext(ctx, "SELECT @@autocommit").Scan(&autocommit); err != nil {
		return c.execError(ctx, err)
	}
	open := autocommit == 0
	if !open {
		var count int64
		var err error
		switch c.variant {
		case VariantMariaDB:
			err = conn.QueryRowContext(ctx, "SELECT @@in_transaction").Scan(&count)
		case VariantTiDB:
			err = conn.QueryRowContext(ctx, "SELECT @@tidb_current_ts").Scan(&count)
		default:
			err = conn.QueryRowContext(ctx, "SELECT COUNT(*) FROM information_schema.innodb_trx WHERE trx_mysql_thread_id = CONNECTION_ID()").Scan(&count)
		}
		if err != nil {
			return c.execError(ctx, err)
		}
		open = count != 0
	}
	if open {
		return engine.Errorf(engine.KindUnsupported, c.id, "explain", "a transaction is open on this connection; commit or roll it back before analysing a statement that writes")
	}
	return nil
}

// runInterruptible runs fn on a context that cancelling ctx does not cancel,
// and sends KILL QUERY when ctx ends, as Execute does: the driver would
// otherwise close the socket and lose the session.
func (c *Conn) runInterruptible(ctx context.Context, fn func(qctx context.Context) error) (err error) {
	qctx, cutSocket := context.WithCancel(context.WithoutCancel(ctx))
	defer cutSocket()
	done := make(chan struct{})
	var wg sync.WaitGroup
	var mu sync.Mutex
	cancelled := false
	wg.Add(1)
	go func() {
		defer wg.Done()
		defer func() {
			if r := recover(); r != nil {
				slog.Error("mysql: explain cancel watcher panic", "panic", fmt.Sprint(r), "stack", string(debug.Stack()))
			}
		}()
		select {
		case <-ctx.Done():
			mu.Lock()
			cancelled = true
			mu.Unlock()
			if c.killQuery() != nil {
				cutSocket()
			}
		case <-done:
		}
	}()
	defer func() {
		close(done)
		wg.Wait()
		mu.Lock()
		was := cancelled
		mu.Unlock()
		if was && err == nil {
			err = &engine.Error{Kind: engine.KindCanceled, Engine: c.id, Op: "explain", Msg: "explain cancelled"}
		}
	}()
	return fn(qctx)
}
