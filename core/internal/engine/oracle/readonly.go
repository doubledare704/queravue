package oracle

import (
	"context"
	"errors"

	"github.com/doubledare704/queravue/core/internal/engine"
)

var _ engine.ReadOnlyExecutor = (*Conn)(nil)

// ExecuteReadOnly implements engine.ReadOnlyExecutor with SET TRANSACTION
// READ ONLY. A function with an autonomous transaction escapes it, so
// production tiles also need a verified read-only account (ADR 0038 §3).
func (c *Conn) ExecuteReadOnly(ctx context.Context, stmt engine.Statement, sink engine.RowSink) (sum engine.Summary, err error) {
	const op = "execute read-only"
	conn, err := c.live(op)
	if err != nil {
		return engine.Summary{}, err
	}
	c.mu.Lock()
	open := c.tx != nil
	c.mu.Unlock()
	if open {
		return engine.Summary{}, engine.Errorf(engine.KindUnsupported, ID, op, "a transaction is open on this session")
	}
	if err := c.beginTransaction(conn); err != nil {
		return engine.Summary{}, err
	}
	// A failed rollback leaves the session's state unknown, so it fails the tile.
	defer func() { err = errors.Join(err, c.endTransaction(context.WithoutCancel(ctx), false)) }()
	if _, err := c.runner(conn).ExecContext(ctx, "SET TRANSACTION READ ONLY"); err != nil {
		return engine.Summary{}, c.execError(ctx, err)
	}
	return c.Execute(ctx, stmt, sink)
}

var _ engine.ReadOnlyAccountVerifier = (*Conn)(nil)

// Lists every privilege of the session beyond reads: system privileges,
// object grants to the user or an enabled role (EXECUTE on SYS packages is
// allowed), grants to PUBLIC on schemas Oracle does not maintain (a default
// install grants PUBLIC writes on SYSTEM and XDB), and any object the user owns.
const writablePrivilegesSQL = `SELECT privilege FROM session_privs
WHERE privilege <> 'CREATE SESSION' AND privilege NOT LIKE 'SELECT %' AND privilege NOT LIKE 'READ %'
UNION ALL
SELECT privilege FROM all_tab_privs
WHERE (grantee = USER OR grantee IN (SELECT role FROM session_roles))
  AND privilege NOT IN ('SELECT', 'READ', 'INHERIT PRIVILEGES') AND NOT (privilege = 'EXECUTE' AND table_schema = 'SYS')
UNION ALL
SELECT privilege FROM all_tab_privs
WHERE grantee = 'PUBLIC' AND privilege NOT IN ('SELECT', 'READ', 'INHERIT PRIVILEGES')
  AND table_schema IN (SELECT username FROM all_users WHERE oracle_maintained = 'N')
UNION ALL
SELECT 'OWNS ' || object_type FROM user_objects WHERE ROWNUM = 1`

// AccountIsReadOnly implements engine.ReadOnlyAccountVerifier.
func (c *Conn) AccountIsReadOnly(ctx context.Context) (bool, error) {
	conn, err := c.live("verify read-only account")
	if err != nil {
		return false, err
	}
	rows, err := c.runner(conn).QueryContext(ctx, writablePrivilegesSQL)
	if err != nil {
		return false, c.execError(ctx, err)
	}
	writable, err := c.collectStrings(ctx, rows)
	return err == nil && len(writable) == 0, err
}
