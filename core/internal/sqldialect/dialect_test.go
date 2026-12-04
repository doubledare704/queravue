package sqldialect_test

import (
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

func TestDialects(t *testing.T) {
	ts := time.Date(2026, 1, 2, 3, 4, 5, 0, time.UTC)
	tests := []struct {
		name string
		d    sqldialect.Dialect

		quote, qualified, ph2, order, page, lit string
		stable                                  bool
	}{
		{"postgres", sqldialect.Postgres, `"a""b"`, `"s"."t"`, "$2", `"c" DESC NULLS LAST`, `SELECT 1 LIMIT 10`, `'it''s'`, true},
		{"sqlite-main", sqldialect.SQLite, `"a""b"`, `"t"`, "?", `"c" DESC NULLS LAST`, `SELECT 1 LIMIT 10`, `'it''s'`, true},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := tt.d.QuoteIdent(`a"b`); got != tt.quote {
				t.Errorf("QuoteIdent = %s, want %s", got, tt.quote)
			}
			schema := "s"
			if tt.name == "sqlite-main" {
				schema = "main"
			}
			if got := tt.d.QualifyTable(schema, "t"); got != tt.qualified {
				t.Errorf("QualifyTable = %s, want %s", got, tt.qualified)
			}
			if got := tt.d.Placeholder(2); got != tt.ph2 {
				t.Errorf("Placeholder = %s, want %s", got, tt.ph2)
			}
			if got := tt.d.OrderTerm(`"c"`, true, sqldialect.NullsLast); got != tt.order {
				t.Errorf("OrderTerm = %s, want %s", got, tt.order)
			}
			got, stable := tt.d.Paginate("SELECT 1", 10, false)
			if got != tt.page || stable != tt.stable {
				t.Errorf("Paginate = %q,%v want %q,%v", got, stable, tt.page, tt.stable)
			}
			if got := tt.d.FormatLiteral(engine.Text("it's")); got != tt.lit {
				t.Errorf("FormatLiteral = %s, want %s", got, tt.lit)
			}
			if got := tt.d.FormatLiteral(engine.Timestamptz(ts)); got != `'2026-01-02 03:04:05Z'` {
				t.Errorf("timestamp literal = %s", got)
			}
		})
	}
}

func TestOfWithoutProvider(t *testing.T) {
	if _, ok := sqldialect.Of(nil); ok {
		t.Fatal("nil conn must not provide a dialect")
	}
}

func TestFor(t *testing.T) {
	cases := []struct {
		lexer sqlsplit.Dialect
		want  sqldialect.Dialect
	}{
		{sqlsplit.Postgres, sqldialect.Postgres},
		{sqlsplit.SQLite, sqldialect.SQLite},
		{sqlsplit.MySQL, sqldialect.MySQL},
		{sqlsplit.MSSQL, sqldialect.MSSQL},
		{sqlsplit.ClickHouse, sqldialect.ClickHouse},
		{sqlsplit.Oracle, sqldialect.Oracle},
		{sqlsplit.DuckDB, sqldialect.DuckDB},
		{sqlsplit.MongoSQL, sqldialect.Postgres},
	}
	for _, tc := range cases {
		if got := sqldialect.For(tc.lexer); got.ID() != tc.want.ID() {
			t.Errorf("For(%d) = %s, want %s", tc.lexer, got.ID(), tc.want.ID())
		}
	}
}

func TestMySQL(t *testing.T) {
	d := sqldialect.MySQL
	checks := []struct{ name, got, want string }{
		{"quote", d.QuoteIdent("a`b"), "`a``b`"},
		{"qualify", d.QualifyTable("db", "t"), "`db`.`t`"},
		{"qualify no schema", d.QualifyTable("", "t"), "`t`"},
		{"placeholder", d.Placeholder(3), "?"},
		{"nulls last", d.OrderTerm("`c`", true, sqldialect.NullsLast), "`c` IS NULL ASC, `c` DESC"},
		{"nulls first", d.OrderTerm("`c`", false, sqldialect.NullsFirst), "`c` IS NULL DESC, `c` ASC"},
		{"default order", d.OrderTerm("`c`", false, sqldialect.NullsDefault), "`c` ASC"},
		{"string", d.FormatLiteral(engine.Text(`a\b'c`)), `'a\\b''c'`},
		{"timestamp", d.FormatLiteral(engine.Timestamptz(time.Date(2026, 1, 2, 3, 4, 5, 0, time.UTC))), "'2026-01-02 03:04:05'"},
	}
	for _, c := range checks {
		if c.got != c.want {
			t.Errorf("%s = %s, want %s", c.name, c.got, c.want)
		}
	}
	if got, stable := d.Paginate("SELECT 1", 7, false); got != "SELECT 1 LIMIT 7" || !stable {
		t.Errorf("Paginate = %q %v", got, stable)
	}
}

func TestMSSQL(t *testing.T) {
	d := sqldialect.MSSQL
	checks := []struct{ name, got, want string }{
		{"quote", d.QuoteIdent("a]b"), "[a]]b]"},
		{"qualify", d.QualifyTable("dbo", "t"), "[dbo].[t]"},
		{"qualify in", d.QualifyTableIn("shop", "sales", "t"), "[shop].[sales].[t]"},
		{"qualify in default schema", d.QualifyTableIn("shop", "", "t"), "[shop].[dbo].[t]"},
		{"qualify in no db", d.QualifyTableIn("", "sales", "t"), "[sales].[t]"},
		{"placeholder", d.Placeholder(3), "@p3"},
		{"begin", d.Begin(), "BEGIN TRANSACTION;"},
		{"nulls last", d.OrderTerm("[c]", true, sqldialect.NullsLast), "CASE WHEN [c] IS NULL THEN 1 ELSE 0 END, [c] DESC"},
		{"nulls first", d.OrderTerm("[c]", false, sqldialect.NullsFirst), "CASE WHEN [c] IS NULL THEN 0 ELSE 1 END, [c] ASC"},
		{"string", d.FormatLiteral(engine.Text("it's")), "N'it''s'"},
		{"bool", d.FormatLiteral(engine.Bool(true)), "1"},
		{"bytes", d.FormatLiteral(engine.Bytes([]byte{0, 0xff})), "0x00FF"},
		{"timestamp", d.FormatLiteral(engine.Timestamptz(time.Date(2026, 1, 2, 3, 4, 5, 0, time.UTC))), "'2026-01-02 03:04:05 +00:00'"},
	}
	for _, c := range checks {
		if c.got != c.want {
			t.Errorf("%s = %s, want %s", c.name, c.got, c.want)
		}
	}
	got, stable := d.Paginate("SELECT * FROM t", 5, false)
	if got != "SELECT * FROM t ORDER BY (SELECT NULL) OFFSET 0 ROWS FETCH NEXT 5 ROWS ONLY" || stable {
		t.Errorf("unordered Paginate = %q stable=%v", got, stable)
	}
	got, stable = d.Paginate("SELECT * FROM t ORDER BY a", 5, true)
	if got != "SELECT * FROM t ORDER BY a OFFSET 0 ROWS FETCH NEXT 5 ROWS ONLY" || !stable {
		t.Errorf("ordered Paginate = %q stable=%v", got, stable)
	}
	if got, stable := d.Paginate("SELECT 1", 0, false); got != "SELECT 1" || !stable {
		t.Errorf("no limit = %q %v", got, stable)
	}
}
