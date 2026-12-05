package main

import (
	"database/sql"
	"fmt"
	"os"
	"strings"
	"unicode/utf8"

	_ "github.com/go-sql-driver/mysql"
	_ "github.com/jackc/pgx/v5/stdlib"
	_ "github.com/microsoft/go-mssqldb"
	_ "modernc.org/sqlite"
)

var matrixLabels = []string{
	"decimal(10,2) 1.0", "decimal scale5 1.0", "NULL", "empty string", "bool true",
	"tstz +02:00 .123456789", "ts no tz .123456789", "varchar 'abc  '", "char(5) 'ab'", "text 4-byte+accent",
	"float -0.0", "float NaN", "json {b,a,c:1.50}", "uuid upper", "bytes 00ff", "bigint max", "date",
}

type engineSQL struct {
	name      string
	driver    string
	dsn       string
	setup     []string
	insert    string
	selectSQL string
	collation string
}

func matrixSpike(pgPort, mysqlPort, mssqlPort string) {
	engines := []engineSQL{
		{
			name: "postgres", driver: "pgx", dsn: "postgres://postgres:spike@127.0.0.1:" + pgPort + "/postgres",
			setup: []string{"drop table if exists m", `create table m (v1 numeric(10,2), v2 numeric(10,5), v3 text, v4 text, v5 boolean, v6 timestamptz, v7 timestamp(6), v8 varchar(10), v9 char(5), v10 text, v11 double precision, v12 double precision, v13 jsonb, v14 uuid, v15 bytea, v16 bigint, v17 date)`},
			insert: `insert into m values (1.0, 1.0, null, '', true, '2026-01-02 03:04:05.123456789+02:00', '2026-01-02 03:04:05.123456789', 'abc  ', 'ab', '😀 ünï', '-0', 'NaN', '{"b":1,"a":2,"c":1.50}', 'A0EEBC99-9C0B-4EF8-BB6D-6BB9BD380A11', '\x00ff', 9223372036854775807, '2026-01-02')`,
			selectSQL: "select v1,v2,v3,v4,v5,v6,v7,v8,v9,v10,v11,v12,v13::text,v14,v15,v16,v17 from m",
			collation: "select 'a'='A', 'a'='a '",
		},
		{
			name: "mysql", driver: "mysql", dsn: "root:spike@tcp(127.0.0.1:" + mysqlPort + ")/mysql",
			setup: []string{"drop table if exists m", "create table m (v1 decimal(10,2), v2 decimal(10,5), v3 text, v4 text, v5 boolean, v6 timestamp(6) null, v7 datetime(6), v8 varchar(10), v9 char(5), v10 text, v11 double, v12 double, v13 json, v14 char(36), v15 varbinary(10), v16 bigint, v17 date)"},
			insert: "insert into m values (1.0, 1.0, null, '', true, '2026-01-02 03:04:05.123456789+02:00', '2026-01-02 03:04:05.123456789', 'abc  ', 'ab', '😀 ünï', -0e0, null, '{\"b\":1,\"a\":2,\"c\":1.50}', 'A0EEBC99-9C0B-4EF8-BB6D-6BB9BD380A11', x'00ff', 9223372036854775807, '2026-01-02')",
			selectSQL: "select * from m",
			collation: "select 'a'='A', 'a'='a '",
		},
		{
			name: "mssql", driver: "sqlserver", dsn: "sqlserver://sa:Queravue_dev1@127.0.0.1:" + mssqlPort + "?database=master&encrypt=disable",
			setup: []string{"drop table if exists m", "create table m (v1 decimal(10,2), v2 decimal(10,5), v3 nvarchar(50), v4 nvarchar(50), v5 bit, v6 datetimeoffset(7), v7 datetime2(7), v8 varchar(10), v9 char(5), v10 nvarchar(50), v11 float, v12 float, v13 nvarchar(max), v14 uniqueidentifier, v15 varbinary(10), v16 bigint, v17 date)"},
			insert: "insert into m values (1.0, 1.0, null, '', 1, '2026-01-02 03:04:05.1234567 +02:00', '2026-01-02 03:04:05.1234567', 'abc  ', 'ab', N'😀 ünï', cast('-0' as float), null, N'{\"b\":1,\"a\":2,\"c\":1.50}', 'a0eebc99-9c0b-4ef8-bb6d-6bb9bd380a11', 0x00ff, 9223372036854775807, '2026-01-02')",
			selectSQL: "select * from m",
			collation: "select case when 'a'='A' then 1 else 0 end, case when 'a'='a ' then 1 else 0 end",
		},
		{
			name: "sqlite", driver: "sqlite", dsn: ":memory:",
			setup: []string{"create table m (v1 numeric, v2 numeric, v3 text, v4 text, v5 boolean, v6 text, v7 text, v8 varchar(10), v9 char(5), v10 text, v11 real, v12 real, v13 text, v14 text, v15 blob, v16 bigint, v17 date)"},
			insert: `insert into m values (1.0, 1.0, null, '', 1, '2026-01-02T03:04:05.123456789+02:00', '2026-01-02T03:04:05.123456789', 'abc  ', 'ab', '😀 ünï', -0.0, null, '{"b":1,"a":2,"c":1.50}', 'A0EEBC99-9C0B-4EF8-BB6D-6BB9BD380A11', x'00ff', 9223372036854775807, '2026-01-02')`,
			selectSQL: "select * from m",
			collation: "select 'a'='A', 'a'='a '",
		},
	}
	table := make([][]string, len(matrixLabels))
	for i := range table {
		table[i] = make([]string, len(engines))
	}
	var coll []string
	for ei, e := range engines {
		db, err := sql.Open(e.driver, e.dsn)
		must(err)
		db.SetMaxOpenConns(1)
		for _, s := range e.setup {
			if _, err := db.Exec(s); err != nil {
				fmt.Fprintln(os.Stderr, e.name, "setup:", err)
				os.Exit(1)
			}
		}
		if _, err := db.Exec(e.insert); err != nil {
			fmt.Fprintln(os.Stderr, e.name, "insert:", err)
			os.Exit(1)
		}
		rows, err := db.Query(e.selectSQL)
		must(err)
		cols, _ := rows.Columns()
		vals := make([]any, len(cols))
		ptrs := make([]any, len(cols))
		for i := range vals {
			ptrs[i] = &vals[i]
		}
		if rows.Next() {
			must(rows.Scan(ptrs...))
		}
		rows.Close()
		for i := range matrixLabels {
			table[i][ei] = show(vals[i])
		}
		var a, b any
		must(db.QueryRow(e.collation).Scan(&a, &b))
		coll = append(coll, fmt.Sprintf("%s: 'a'='A' -> %v, 'a'='a ' -> %v", e.name, a, b))
		db.Close()
	}
	for i, l := range matrixLabels {
		parts := make([]string, len(engines))
		for ei, e := range engines {
			parts[ei] = e.name + "=" + table[i][ei]
		}
		result("%-24s | %s", l, strings.Join(parts, " | "))
	}
	for _, c := range coll {
		result("key equality under default collation: %s", c)
	}
}

func show(v any) string {
	switch x := v.(type) {
	case nil:
		return "NULL"
	case []byte:
		if utf8.Valid(x) && !strings.ContainsRune(string(x), 0) {
			return fmt.Sprintf("bytes(%q)", x)
		}
		return fmt.Sprintf("bytes(%x)", x)
	case string:
		return fmt.Sprintf("string(%q)", x)
	default:
		return fmt.Sprintf("%T(%v)", v, v)
	}
}
