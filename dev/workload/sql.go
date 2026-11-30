package main

import (
	"context"
	"database/sql"
	"fmt"
	"net"
	"net/url"

	_ "github.com/go-sql-driver/mysql"
	_ "github.com/jackc/pgx/v5/stdlib"
	_ "github.com/microsoft/go-mssqldb"
)

type sqlRunner struct {
	db     *sql.DB
	engine string
}

func open(ctx context.Context, engineID string) (runner, error) {
	if engineID == "mongo" {
		return openMongo(ctx)
	}
	driver, dsn := "", ""
	switch engineID {
	case "postgres":
		driver = "pgx"
		dsn = fmt.Sprintf("postgres://%s:%s@%s/%s?sslmode=disable",
			env("PG_USER", "queravue"), env("PG_PASSWORD", "queravue"),
			net.JoinHostPort(env("PG_HOST", "127.0.0.1"), env("PG_PORT", "5432")), env("PG_DB", "queravue"))
	case "mysql":
		driver = "mysql"
		dsn = fmt.Sprintf("root:%s@tcp(%s)/queravue?tls=false&multiStatements=false&maxAllowedPacket=0",
			env("MYSQL_ROOT_PASSWORD", "queravue"), net.JoinHostPort(env("MYSQL_HOST", "127.0.0.1"), env("MYSQL_PORT", "3306")))
	case "mssql":
		driver = "sqlserver"
		q := url.Values{"database": {"queravue"}, "TrustServerCertificate": {"true"}}
		u := url.URL{Scheme: "sqlserver", User: url.UserPassword("sa", env("MSSQL_SA_PASSWORD", "Queravue_dev1")),
			Host: net.JoinHostPort(env("MSSQL_HOST", "127.0.0.1"), env("MSSQL_PORT", "1433")), RawQuery: q.Encode()}
		dsn = u.String()
	default:
		return nil, fmt.Errorf("unknown engine %q", engineID)
	}
	db, err := sql.Open(driver, dsn)
	if err != nil {
		return nil, err
	}
	db.SetMaxOpenConns(8)
	if err := db.PingContext(ctx); err != nil {
		return nil, fmt.Errorf("%s: %w (is `make db-up` running?)", engineID, err)
	}
	return &sqlRunner{db: db, engine: engineID}, nil
}

func (r *sqlRunner) close() { _ = r.db.Close() }

func (r *sqlRunner) exec(ctx context.Context, stmt string) error {
	if _, err := r.db.ExecContext(ctx, stmt); err != nil {
		return fmt.Errorf("%s: %w", r.engine, err)
	}
	return nil
}

func (r *sqlRunner) tableRows(ctx context.Context) int {
	var n int
	if err := r.db.QueryRowContext(ctx, "SELECT COUNT(*) FROM workload_events").Scan(&n); err != nil {
		return 0
	}
	return n
}

func (r *sqlRunner) setup(ctx context.Context, rows int, resetStats bool) error {
	if r.tableRows(ctx) != rows {
		conn, err := r.db.Conn(ctx)
		if err != nil {
			return err
		}
		defer func() { _ = conn.Close() }()
		for _, stmt := range r.rebuild(rows) {
			if _, err := conn.ExecContext(ctx, stmt); err != nil {
				return fmt.Errorf("%s: %w", r.engine, err)
			}
		}
	}
	if !resetStats {
		return nil
	}
	for _, stmt := range r.resetStatistics() {
		if err := r.exec(ctx, stmt); err != nil && r.engine != "mssql" {
			return err
		}
	}
	return nil
}

func (r *sqlRunner) rebuild(rows int) []string {
	switch r.engine {
	case "postgres":
		return []string{
			"DROP TABLE IF EXISTS workload_events", "DROP TABLE IF EXISTS workload_regions", "DROP TABLE IF EXISTS workload_users",
			"CREATE TABLE workload_users (id int PRIMARY KEY, name text)",
			"CREATE TABLE workload_regions (id int PRIMARY KEY, name text)",
			"CREATE TABLE workload_events (id int PRIMARY KEY, user_id int, kind text, payload text, created timestamptz)",
			"INSERT INTO workload_users SELECT g, 'user ' || g FROM generate_series(1, 1000) g",
			"INSERT INTO workload_regions SELECT g, 'region ' || g FROM generate_series(1, 20) g",
			fmt.Sprintf(`INSERT INTO workload_events SELECT g, 1 + g %% 1000, 'k' || (g %% 8), md5(g::text), now() - (g %% 100000) * interval '1 second'
				FROM generate_series(1, %d) g`, rows),
			"ANALYZE workload_users", "ANALYZE workload_regions", "ANALYZE workload_events",
		}
	case "mysql":
		return []string{
			"DROP TABLE IF EXISTS workload_events", "DROP TABLE IF EXISTS workload_regions", "DROP TABLE IF EXISTS workload_users",
			"CREATE TABLE workload_users (id INT PRIMARY KEY, name VARCHAR(40))",
			"CREATE TABLE workload_regions (id INT PRIMARY KEY, name VARCHAR(40))",
			"CREATE TABLE workload_events (id INT PRIMARY KEY, user_id INT, kind VARCHAR(8), payload VARCHAR(40), created DATETIME)",
			fmt.Sprintf("SET SESSION cte_max_recursion_depth = %d", max(rows+1, 1000)),
			"INSERT INTO workload_users WITH RECURSIVE n(g) AS (SELECT 1 UNION ALL SELECT g + 1 FROM n WHERE g < 1000) SELECT g, CONCAT('user ', g) FROM n",
			"INSERT INTO workload_regions WITH RECURSIVE n(g) AS (SELECT 1 UNION ALL SELECT g + 1 FROM n WHERE g < 20) SELECT g, CONCAT('region ', g) FROM n",
			fmt.Sprintf(`INSERT INTO workload_events WITH RECURSIVE n(g) AS (SELECT 1 UNION ALL SELECT g + 1 FROM n WHERE g < %d)
				SELECT g, 1 + g %% 1000, CONCAT('k', g %% 8), MD5(g), NOW() - INTERVAL (g %% 100000) SECOND FROM n`, rows),
			"ANALYZE TABLE workload_users, workload_regions, workload_events",
		}
	default:
		return []string{
			"DROP TABLE IF EXISTS workload_events", "DROP TABLE IF EXISTS workload_regions", "DROP TABLE IF EXISTS workload_users",
			"CREATE TABLE workload_users (id INT PRIMARY KEY, name VARCHAR(40))",
			"CREATE TABLE workload_regions (id INT PRIMARY KEY, name VARCHAR(40))",
			"CREATE TABLE workload_events (id INT PRIMARY KEY, user_id INT, kind VARCHAR(8), payload VARCHAR(40), created DATETIME2)",
			"INSERT INTO workload_users SELECT TOP (1000) ROW_NUMBER() OVER (ORDER BY (SELECT 1)), 'user' FROM sys.all_columns a CROSS JOIN sys.all_columns b",
			"INSERT INTO workload_regions SELECT TOP (20) ROW_NUMBER() OVER (ORDER BY (SELECT 1)), 'region' FROM sys.all_columns",
			fmt.Sprintf(`INSERT INTO workload_events SELECT g, 1 + g %% 1000, CONCAT('k', g %% 8), CONVERT(VARCHAR(32), HASHBYTES('MD5', CONVERT(VARCHAR(12), g)), 2), DATEADD(SECOND, -(g %% 100000), SYSUTCDATETIME())
				FROM (SELECT TOP (%d) ROW_NUMBER() OVER (ORDER BY (SELECT 1)) AS g FROM sys.all_columns a CROSS JOIN sys.all_columns b CROSS JOIN sys.all_columns c) nums`, rows),
			"UPDATE STATISTICS workload_events", "UPDATE STATISTICS workload_regions",
		}
	}
}

func (r *sqlRunner) resetStatistics() []string {
	switch r.engine {
	case "postgres":
		return []string{"SELECT pg_stat_statements_reset()"}
	case "mysql":
		return []string{"TRUNCATE TABLE performance_schema.events_statements_summary_by_digest"}
	default:
		return []string{"DBCC FREEPROCCACHE", "ALTER DATABASE queravue SET QUERY_STORE CLEAR"}
	}
}

func (r *sqlRunner) cheap(ctx context.Context, n int) error {
	switch n % 3 {
	case 0:
		return r.drain(ctx, fmt.Sprintf("SELECT name FROM workload_users WHERE id = %d", 1+n%900))
	case 1:
		return r.drain(ctx, "SELECT COUNT(*) FROM workload_regions")
	}
	return r.drain(ctx, fmt.Sprintf("SELECT id, kind FROM workload_events WHERE id = %d", 1+n%900))
}

func (r *sqlRunner) planted(ctx context.Context, _ string, q plantedQuery) error {
	return r.drain(ctx, q.Text)
}

func (r *sqlRunner) drain(ctx context.Context, stmt string) error {
	rows, err := r.db.QueryContext(ctx, stmt)
	if err != nil {
		return fmt.Errorf("%s: %w", r.engine, err)
	}
	defer func() { _ = rows.Close() }()
	for rows.Next() {
	}
	return rows.Err()
}
