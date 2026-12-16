package readonly

import (
	"testing"

	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

func TestGuardAcceptsReads(t *testing.T) {
	for _, tc := range []struct {
		d    sqlsplit.Dialect
		text string
		want string
	}{
		{sqlsplit.Postgres, "SELECT count(*) FROM orders;", "SELECT count(*) FROM orders"},
		{sqlsplit.Postgres, "-- title: Orders\nSELECT 1", "SELECT 1"},
		{sqlsplit.Postgres, "WITH t AS (SELECT 1 AS n) SELECT n FROM t", ""},
		{sqlsplit.Postgres, "VALUES (1), (2)", ""},
		{sqlsplit.Postgres, "SELECT 'DELETE FROM orders' AS note", ""},
		{sqlsplit.Postgres, "SELECT 1 /* UPDATE orders SET x = 1 */", ""},
		{sqlsplit.Postgres, `SELECT "sleep" FROM t`, ""},
		{sqlsplit.Postgres, "SELECT sleep, benchmark FROM metrics", ""},
		{sqlsplit.Postgres, "SELECT substring(name FROM 1 FOR 3) FROM t", ""},
		{sqlsplit.Postgres, "SELECT share FROM portfolio", ""},
		{sqlsplit.MySQL, "SELECT `count` FROM t # comment", ""},
		{sqlsplit.MySQL, "SELECT 1 /* plain comment */", ""},
		{sqlsplit.MSSQL, "SELECT TOP 10 * FROM [orders]", ""},
		{sqlsplit.MSSQL, "SELECT a FROM t UNION ALL SELECT a FROM u\nEXCEPT SELECT a FROM v", ""},
		{sqlsplit.MSSQL, "WITH c AS (SELECT 1 AS n), d AS (SELECT n FROM c) SELECT (SELECT max(n) FROM d) AS m", ""},
		{sqlsplit.MSSQL, "SELECT CASE WHEN x > 0 THEN 1 ELSE 0 END FROM t WITH (NOLOCK) INNER JOIN u ON t.id = u.id OPTION (HASH JOIN)", ""},
		{sqlsplit.MSSQL, "SELECT * FROM t ORDER BY id OFFSET 10 ROWS FETCH NEXT 5 ROWS ONLY", ""},
		{sqlsplit.MSSQL, "SELECT [delete], [set] FROM t", ""},
		{sqlsplit.Oracle, "SELECT /*+ INDEX(o) */ * FROM orders o", ""},
		{sqlsplit.ClickHouse, "SELECT count() FROM events", ""},
		{sqlsplit.SQLite, "SELECT * FROM t", ""},
	} {
		stmt, refusal := Guard(tc.d, tc.text)
		if refusal != "" {
			t.Errorf("Guard(%q) refused: %s", tc.text, refusal)
			continue
		}
		if tc.want != "" && stmt != tc.want {
			t.Errorf("Guard(%q) = %q, want %q", tc.text, stmt, tc.want)
		}
	}
}

func TestGuardRefusesEverythingElse(t *testing.T) {
	for _, tc := range []struct {
		name string
		d    sqlsplit.Dialect
		text string
	}{
		{"empty", sqlsplit.Postgres, ""},
		{"comment only", sqlsplit.Postgres, "-- nothing here"},
		{"two statements", sqlsplit.Postgres, "SELECT 1; SELECT 2"},
		{"read then write", sqlsplit.Postgres, "SELECT 1; DELETE FROM orders"},
		{"write hidden after comment", sqlsplit.Postgres, "SELECT 1; /* x */ DROP TABLE orders"},
		{"insert", sqlsplit.Postgres, "INSERT INTO t VALUES (1)"},
		{"update", sqlsplit.Postgres, "UPDATE t SET a = 1"},
		{"delete", sqlsplit.Postgres, "DELETE FROM t"},
		{"merge", sqlsplit.Postgres, "MERGE INTO t USING s ON true WHEN MATCHED THEN DELETE"},
		{"cte insert", sqlsplit.Postgres, "WITH x AS (INSERT INTO t VALUES (1) RETURNING *) SELECT * FROM x"},
		{"cte update", sqlsplit.Postgres, "WITH x AS (UPDATE t SET a = 1 RETURNING *) SELECT * FROM x"},
		{"cte delete", sqlsplit.Postgres, "WITH x AS (DELETE FROM t RETURNING *) SELECT count(*) FROM x"},
		{"select into", sqlsplit.Postgres, "SELECT * INTO copy FROM t"},
		{"select into outfile", sqlsplit.MySQL, "SELECT * FROM t INTO OUTFILE '/tmp/x'"},
		{"parenthesized into outfile", sqlsplit.MySQL, "(SELECT * FROM orders INTO OUTFILE '/tmp/dump.csv')"},
		{"union into outfile", sqlsplit.MySQL, "SELECT 1 UNION (SELECT * FROM orders INTO OUTFILE '/tmp/dump.csv')"},
		{"parenthesized select into", sqlsplit.MSSQL, "(SELECT * INTO copy FROM orders)"},
		{"t-sql batch of reads", sqlsplit.MSSQL, "SELECT 1\nSELECT 2"},
		{"t-sql read then write", sqlsplit.MSSQL, "SELECT 1 DELETE FROM orders"},
		{"t-sql read then exec", sqlsplit.MSSQL, "SELECT * FROM t\nEXEC dbo.purge"},
		{"t-sql read then merge", sqlsplit.MSSQL, "SELECT 1 MERGE t USING s ON 1 = 1 WHEN MATCHED THEN DELETE;"},
		{"t-sql read after subquery", sqlsplit.MSSQL, "SELECT (SELECT 1) SELECT 2"},
		{"t-sql cte write", sqlsplit.MSSQL, "SELECT 1 WITH x AS (SELECT 1 AS n) DELETE FROM orders"},
		{"for update", sqlsplit.Postgres, "SELECT * FROM t FOR UPDATE"},
		{"for no key update", sqlsplit.Postgres, "SELECT * FROM t FOR NO KEY UPDATE"},
		{"for share", sqlsplit.Postgres, "SELECT * FROM t FOR SHARE"},
		{"for key share", sqlsplit.Postgres, "SELECT * FROM t FOR KEY SHARE"},
		{"lock in share mode", sqlsplit.MySQL, "SELECT * FROM t LOCK IN SHARE MODE"},
		{"call", sqlsplit.Postgres, "CALL refresh()"},
		{"exec", sqlsplit.MSSQL, "EXEC sp_who"},
		{"execute", sqlsplit.MSSQL, "EXECUTE dbo.purge"},
		{"copy to program", sqlsplit.Postgres, "COPY (SELECT 1) TO PROGRAM 'rm -rf /'"},
		{"explain analyze write", sqlsplit.Postgres, "EXPLAIN ANALYZE DELETE FROM t"},
		{"explain", sqlsplit.Postgres, "EXPLAIN SELECT 1"},
		{"ddl", sqlsplit.Postgres, "CREATE TABLE t (a int)"},
		{"truncate", sqlsplit.Postgres, "TRUNCATE t"},
		{"set", sqlsplit.Postgres, "SET default_transaction_read_only = off"},
		{"begin", sqlsplit.Postgres, "BEGIN"},
		{"pragma", sqlsplit.SQLite, "PRAGMA query_only = OFF"},
		{"do block", sqlsplit.Postgres, "DO $$ BEGIN DELETE FROM t; END $$"},
		{"pg_terminate_backend", sqlsplit.Postgres, "SELECT pg_terminate_backend(pid) FROM pg_stat_activity"},
		{"qualified pg_cancel_backend", sqlsplit.Postgres, "SELECT pg_catalog.pg_cancel_backend(42)"},
		{"quoted pg_reload_conf", sqlsplit.Postgres, `SELECT "pg_reload_conf"()`},
		{"spaced call", sqlsplit.Postgres, "SELECT pg_switch_wal  ()"},
		{"comment before paren", sqlsplit.Postgres, "SELECT pg_rotate_logfile/**/()"},
		{"advisory lock", sqlsplit.Postgres, "SELECT pg_advisory_lock(1)"},
		{"try advisory lock", sqlsplit.Postgres, "SELECT pg_try_advisory_xact_lock(1)"},
		{"dblink", sqlsplit.Postgres, "SELECT * FROM dblink('host=x', 'DELETE FROM t') AS r(a int)"},
		{"dblink_exec", sqlsplit.Postgres, "SELECT dblink_exec('DELETE FROM t')"},
		{"lo_import", sqlsplit.Postgres, "SELECT lo_import('/etc/passwd')"},
		{"lo_export", sqlsplit.Postgres, "SELECT lo_export(1, '/tmp/x')"},
		{"pg_logical_emit_message", sqlsplit.Postgres, "SELECT pg_logical_emit_message(true, 'p', 'x')"},
		{"set_config", sqlsplit.Postgres, "SELECT set_config('default_transaction_read_only', 'off', false)"},
		{"set_config in subquery", sqlsplit.Postgres, "SELECT * FROM (SELECT set_config('a', 'b', true)) s"},
		{"get_lock", sqlsplit.MySQL, "SELECT GET_LOCK('x', 10)"},
		{"release_lock", sqlsplit.MySQL, "SELECT RELEASE_LOCK('x')"},
		{"release_all_locks", sqlsplit.MySQL, "SELECT RELEASE_ALL_LOCKS()"},
		{"sleep", sqlsplit.MySQL, "SELECT SLEEP(100)"},
		{"benchmark", sqlsplit.MySQL, "SELECT BENCHMARK(100000000, MD5('x'))"},
		{"backticked sleep", sqlsplit.MySQL, "SELECT `sleep`(1)"},
		{"mysql executable comment", sqlsplit.MySQL, "SELECT 1 /*!50000 , SLEEP(10) */"},
		{"mariadb executable comment", sqlsplit.MySQL, "SELECT 1 /*M! , SLEEP(10) */"},
		{"mssql select into", sqlsplit.MSSQL, "SELECT * INTO #t FROM orders"},
		{"oracle plsql", sqlsplit.Oracle, "BEGIN DELETE FROM t; END;"},
		{"clickhouse insert select", sqlsplit.ClickHouse, "INSERT INTO t SELECT * FROM s"},
		{"clickhouse optimize", sqlsplit.ClickHouse, "OPTIMIZE TABLE t"},
		{"sqlite attach", sqlsplit.SQLite, "ATTACH DATABASE 'x.db' AS x"},
		{"sqlite replace", sqlsplit.SQLite, "REPLACE INTO t VALUES (1)"},
	} {
		if stmt, refusal := Guard(tc.d, tc.text); refusal == "" {
			t.Errorf("%s: Guard(%q) accepted %q", tc.name, tc.text, stmt)
		}
	}
}

func TestHasSecondTSQLStatement(t *testing.T) {
	rejected := []string{
		"SELECT 1 DROP TABLE users",
		"UPDATE t SET a = 1 DROP TABLE users",
		"UPDATE t SET a = 1 UPDATE t SET b = 2",
		"DELETE FROM t DELETE FROM u",
		"INSERT INTO t VALUES (1) EXEC sp",
		"SELECT 1 SELECT 2",
		"ALTER TABLE t DROP TABLE users",
		"UPDATE t SET a = 1 SET @x = 2",
	}
	for _, stmt := range rejected {
		if !HasSecondTSQLStatement(stmt) {
			t.Errorf("HasSecondTSQLStatement(%q) = false, want true", stmt)
		}
	}

	accepted := []string{
		"UPDATE t SET a = 1 WHERE id = 1",
		"DELETE FROM t WHERE id = 1",
		"INSERT INTO t (a) VALUES (1)",
		"INSERT INTO t (a) SELECT a FROM s",
		"WITH c AS (SELECT 1) UPDATE t SET a = 1",
		"ALTER TABLE t DROP COLUMN old_col",
		"CREATE VIEW v AS SELECT 1",
		"SELECT 1 UNION ALL SELECT 2",
		"MERGE INTO t USING s ON t.id = s.id WHEN MATCHED THEN UPDATE SET t.a = s.a WHEN NOT MATCHED THEN INSERT (id) VALUES (s.id)",
		"GRANT SELECT, UPDATE ON t TO app_user",
	}
	for _, stmt := range accepted {
		if HasSecondTSQLStatement(stmt) {
			t.Errorf("HasSecondTSQLStatement(%q) = true, want false", stmt)
		}
	}
}
