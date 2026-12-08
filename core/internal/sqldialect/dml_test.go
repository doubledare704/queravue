package sqldialect

import (
	"errors"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func TestBuildInsertGoldens(t *testing.T) {
	cols := []string{"id", "name", "active"}
	vals := []engine.Value{engine.Int(42), engine.Text("O'Reilly"), engine.Bool(true)}
	cases := []struct {
		name     string
		dialect  Dialect
		table    DMLTable
		inline   bool
		wantSQL  string
		wantPrms int
	}{
		{
			name:     "postgres param",
			dialect:  Postgres,
			table:    DMLTable{Schema: "public", Table: "users"},
			wantSQL:  `INSERT INTO "public"."users" ("id", "name", "active") VALUES ($1, $2, $3)`,
			wantPrms: 3,
		},
		{
			name:     "postgres identity always inline",
			dialect:  Postgres,
			table:    DMLTable{Schema: "public", Table: "users", Identity: IdentityAlways, IdentityCol: "id"},
			inline:   true,
			wantSQL:  `INSERT INTO "public"."users" ("id", "name", "active") OVERRIDING SYSTEM VALUE VALUES (42, 'O''Reilly', TRUE)`,
			wantPrms: 0,
		},
		{
			name:     "mysql param",
			dialect:  MySQL,
			table:    DMLTable{Database: "app", Table: "users"},
			wantSQL:  "INSERT INTO `app`.`users` (`id`, `name`, `active`) VALUES (?, ?, ?)",
			wantPrms: 3,
		},
		{
			name:     "mssql param",
			dialect:  MSSQL,
			table:    DMLTable{Schema: "dbo", Table: "users"},
			wantSQL:  `INSERT INTO [dbo].[users] ([id], [name], [active]) VALUES (@p1, @p2, @p3)`,
			wantPrms: 3,
		},
		{
			name:     "mssql inline",
			dialect:  MSSQL,
			table:    DMLTable{Schema: "dbo", Table: "users"},
			inline:   true,
			wantSQL:  `INSERT INTO [dbo].[users] ([id], [name], [active]) VALUES (42, N'O''Reilly', 1)`,
			wantPrms: 0,
		},
		{
			name:     "sqlite inline",
			dialect:  SQLite,
			table:    DMLTable{Table: "users"},
			inline:   true,
			wantSQL:  `INSERT INTO "users" ("id", "name", "active") VALUES (42, 'O''Reilly', TRUE)`,
			wantPrms: 0,
		},
		{
			name:     "oracle param",
			dialect:  Oracle,
			table:    DMLTable{Schema: "HR", Table: "USERS"},
			wantSQL:  `INSERT INTO "HR"."USERS" ("id", "name", "active") VALUES (:1, :2, :3)`,
			wantPrms: 3,
		},
		{
			name:     "duckdb param",
			dialect:  DuckDB,
			table:    DMLTable{Schema: "main", Table: "users"},
			wantSQL:  `INSERT INTO "main"."users" ("id", "name", "active") VALUES (?, ?, ?)`,
			wantPrms: 3,
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got, err := BuildInsert(tc.dialect, tc.table, cols, vals, tc.inline)
			if err != nil {
				t.Fatalf("unexpected error: %v", err)
			}
			if got.SQL != tc.wantSQL {
				t.Fatalf("SQL:\n got: %s\nwant: %s", got.SQL, tc.wantSQL)
			}
			if len(got.Params) != tc.wantPrms {
				t.Fatalf("params = %d, want %d", len(got.Params), tc.wantPrms)
			}
		})
	}
}

func TestBuildUpdateAndDeleteGoldens(t *testing.T) {
	setCols := []string{"name"}
	setVals := []engine.Value{engine.Text("café")}
	keyCols := []string{"tenant_id", "id"}
	keyVals := []engine.Value{engine.Int(7), engine.Int(99)}

	upPG, err := BuildUpdate(Postgres, DMLTable{Schema: "s", Table: "items"}, setCols, setVals, keyCols, keyVals, false)
	if err != nil {
		t.Fatal(err)
	}
	wantPG := `UPDATE "s"."items" SET "name" = $1 WHERE "tenant_id" = $2 AND "id" = $3`
	if upPG.SQL != wantPG || len(upPG.Params) != 3 {
		t.Fatalf("pg update = %s (%d params), want %s", upPG.SQL, len(upPG.Params), wantPG)
	}

	delMS, err := BuildDelete(MSSQL, DMLTable{Schema: "dbo", Table: "items"}, keyCols, keyVals, true)
	if err != nil {
		t.Fatal(err)
	}
	wantMS := `DELETE FROM [dbo].[items] WHERE [tenant_id] = 7 AND [id] = 99`
	if delMS.SQL != wantMS || len(delMS.Params) != 0 {
		t.Fatalf("mssql delete = %s, want %s", delMS.SQL, wantMS)
	}
}

func TestBuildUpsertGoldens(t *testing.T) {
	cols := []string{"id", "name"}
	vals := []engine.Value{engine.Int(1), engine.Text("a")}
	keys := []string{"id"}
	updates := []string{"name"}

	cases := []struct {
		name    string
		dialect Dialect
		table   DMLTable
		updates []string
		inline  bool
		want    string
	}{
		{
			name:    "postgres",
			dialect: Postgres,
			table:   DMLTable{Schema: "public", Table: "t", Identity: IdentityAlways, IdentityCol: "id"},
			updates: updates,
			want:    `INSERT INTO "public"."t" ("id", "name") OVERRIDING SYSTEM VALUE VALUES ($1, $2) ON CONFLICT ("id") DO UPDATE SET "name" = EXCLUDED."name"`,
		},
		{
			name:    "postgres do nothing",
			dialect: Postgres,
			table:   DMLTable{Table: "t"},
			want:    `INSERT INTO "t" ("id", "name") VALUES ($1, $2) ON CONFLICT ("id") DO NOTHING`,
		},
		{
			name:    "sqlite",
			dialect: SQLite,
			table:   DMLTable{Table: "t"},
			updates: updates,
			want:    `INSERT INTO "t" ("id", "name") VALUES (?, ?) ON CONFLICT ("id") DO UPDATE SET "name" = excluded."name"`,
		},
		{
			name:    "mysql",
			dialect: MySQL,
			table:   DMLTable{Database: "db", Table: "t"},
			updates: updates,
			want:    "INSERT INTO `db`.`t` (`id`, `name`) VALUES (?, ?) ON DUPLICATE KEY UPDATE `name` = VALUES(`name`)",
		},
		{
			name:    "mssql merge",
			dialect: MSSQL,
			table:   DMLTable{Schema: "dbo", Table: "t"},
			updates: updates,
			want:    `MERGE INTO [dbo].[t] AS target USING (SELECT @p1 AS [id], @p2 AS [name]) AS source ON (target.[id] = source.[id]) WHEN MATCHED THEN UPDATE SET target.[name] = source.[name] WHEN NOT MATCHED THEN INSERT ([id], [name]) VALUES (source.[id], source.[name]);`,
		},
		{
			name:    "oracle merge",
			dialect: Oracle,
			table:   DMLTable{Schema: "HR", Table: "T"},
			updates: updates,
			want:    `MERGE INTO "HR"."T" target USING (SELECT :1 AS "id", :2 AS "name" FROM DUAL) source ON (target."id" = source."id") WHEN MATCHED THEN UPDATE SET target."name" = source."name" WHEN NOT MATCHED THEN INSERT ("id", "name") VALUES (source."id", source."name")`,
		},
		{
			name:    "duckdb merge",
			dialect: DuckDB,
			table:   DMLTable{Schema: "main", Table: "t"},
			updates: updates,
			inline:  true,
			want:    `MERGE INTO "main"."t" AS target USING (SELECT 1 AS "id", 'a' AS "name") AS source ON (target."id" = source."id") WHEN MATCHED THEN UPDATE SET "name" = source."name" WHEN NOT MATCHED THEN INSERT ("id", "name") VALUES (source."id", source."name")`,
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got, err := BuildUpsert(tc.dialect, tc.table, cols, vals, keys, tc.updates, tc.inline)
			if err != nil {
				t.Fatal(err)
			}
			if got.SQL != tc.want {
				t.Fatalf("SQL:\n got: %s\nwant: %s", got.SQL, tc.want)
			}
		})
	}
}

func TestDMLUnsupportedAndOddIdentifiers(t *testing.T) {
	cols := []string{`order "details"`, "bad`name", "tbl]name", "café_表"}
	vals := []engine.Value{engine.Int(1), engine.Text("x"), engine.Text("y"), engine.Text("z")}

	for _, d := range []Dialect{Postgres, MySQL, MSSQL, SQLite, Oracle, DuckDB} {
		stmt, err := BuildInsert(d, DMLTable{Table: `odd "tbl"`}, cols, vals, true)
		if err != nil {
			t.Fatalf("%s odd ident insert failed: %v", d.ID(), err)
		}
		if !strings.Contains(stmt.SQL, "café_表") {
			t.Fatalf("%s lost unicode ident: %s", d.ID(), stmt.SQL)
		}
	}

	var u *UnsupportedError
	for _, fn := range []func() (DMLStatement, error){
		func() (DMLStatement, error) {
			return BuildInsert(ClickHouse, DMLTable{Table: "t"}, cols[:1], vals[:1], false)
		},
		func() (DMLStatement, error) {
			return BuildUpdate(ClickHouse, DMLTable{Table: "t"}, cols[:1], vals[:1], cols[:1], vals[:1], false)
		},
		func() (DMLStatement, error) {
			return BuildDelete(ClickHouse, DMLTable{Table: "t"}, cols[:1], vals[:1], false)
		},
		func() (DMLStatement, error) {
			return BuildUpsert(ClickHouse, DMLTable{Table: "t"}, cols[:1], vals[:1], cols[:1], nil, false)
		},
	} {
		_, err := fn()
		if !errors.As(err, &u) {
			t.Fatalf("expected UnsupportedError for ClickHouse, got %v", err)
		}
	}

	_, err := BuildInsert(Oracle, DMLTable{Schema: "HR", Table: "T", Identity: IdentityAlways, IdentityCol: "ID"}, cols[:1], vals[:1], false)
	if !errors.As(err, &u) || !strings.Contains(u.Reason, "GENERATED BY DEFAULT AS IDENTITY") {
		t.Fatalf("expected Oracle identity UnsupportedError with fix, got %v", err)
	}
}

func TestIdentityToggleSequenceResetAndDefer(t *testing.T) {
	tbl := DMLTable{Schema: "dbo", Table: "items", Identity: IdentityByDefault, IdentityCol: "id"}
	if got := BuildIdentityInsertToggle(MSSQL, tbl, true); got != "SET IDENTITY_INSERT [dbo].[items] ON" {
		t.Fatalf("identity toggle on = %q", got)
	}
	if got := BuildIdentityInsertToggle(MSSQL, tbl, false); got != "SET IDENTITY_INSERT [dbo].[items] OFF" {
		t.Fatalf("identity toggle off = %q", got)
	}
	if got := BuildIdentityInsertToggle(Postgres, tbl, true); got != "" {
		t.Fatalf("pg identity toggle = %q, want empty", got)
	}

	pgReset := BuildSequenceReset(Postgres, DMLTable{Schema: "public", Table: "items"}, "id")
	if !strings.Contains(pgReset, "pg_get_serial_sequence") || !strings.Contains(pgReset, "setval") {
		t.Fatalf("pg sequence reset = %q", pgReset)
	}
	msReset := BuildSequenceReset(MSSQL, tbl, "id")
	if msReset != `DBCC CHECKIDENT (N'[dbo].[items]', RESEED)` {
		t.Fatalf("mssql sequence reset = %q", msReset)
	}

	if BuildDeferConstraints(Postgres) != "SET CONSTRAINTS ALL DEFERRED" {
		t.Fatalf("pg defer = %q", BuildDeferConstraints(Postgres))
	}
	if BuildDeferConstraints(SQLite) != "PRAGMA defer_foreign_keys = ON" {
		t.Fatalf("sqlite defer = %q", BuildDeferConstraints(SQLite))
	}
	if BuildDeferConstraints(MySQL) != "" {
		t.Fatalf("mysql defer = %q", BuildDeferConstraints(MySQL))
	}
}
