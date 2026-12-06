package schemadiff

import (
	"strings"
	"testing"
)

func TestNormalizeMakesSpellingsEqual(t *testing.T) {
	ptr := func(s string) *string { return &s }
	cases := []struct {
		family      Family
		a, b        string
		defA, defB  *string
		description string
	}{
		{Postgres, "character varying(255)", "varchar(255)", ptr("'x'::character varying"), ptr("'x'"), "pg varchar and cast"},
		{Postgres, "timestamp without time zone", "timestamp", ptr("(now())"), ptr("now()"), "pg timestamp and parens"},
		{Postgres, "int4", "integer", nil, nil, "pg int alias"},
		{MySQL, "int(11)", "INT", ptr("NULL"), nil, "mysql display width and NULL"},
		{MySQL, "integer", "int", ptr("CURRENT_TIMESTAMP()"), ptr("current_timestamp"), "mysql integer and function"},
		{MSSQL, "[nvarchar](50)", "nvarchar(50)", ptr("((0))"), ptr("0"), "mssql brackets and parens"},
		{SQLite, "INTEGER", "integer", ptr("(1)"), ptr("1"), "sqlite affinity"},
		{Postgres, "timestamp(6) with time zone", "timestamptz(6)", ptr("(('x'::character varying))"), ptr("'x'"), "pg precision and nested cast"},
	}
	for _, c := range cases {
		t.Run(c.description, func(t *testing.T) {
			if got, want := normalizeType(c.family, c.a), normalizeType(c.family, c.b); got != want {
				t.Errorf("type %q != %q", got, want)
			}
			ga, gb := normalizeDefault(c.family, c.defA), normalizeDefault(c.family, c.defB)
			if !equalOptional(ga, gb, false) {
				t.Errorf("default %v != %v", ga, gb)
			}
		})
	}
}

func TestNormalizeIsIdempotent(t *testing.T) {
	for _, f := range []Family{Postgres, MySQL, MSSQL, SQLite} {
		for _, typ := range []string{"character varying(10)", "int(11) unsigned", "[decimal](10, 2)", "TIMESTAMP WITH TIME ZONE", "bool"} {
			once := normalizeType(f, typ)
			if twice := normalizeType(f, once); once != twice {
				t.Errorf("%s %q: %q then %q", f, typ, once, twice)
			}
		}
		for _, expr := range []string{"CHECK ((a > 0))", "([a]>(0))", "  a  >  0 ", "((x) OR (y))"} {
			once := normalizeCheck(f, expr)
			if twice := normalizeCheck(f, once); once != twice {
				t.Errorf("%s %q: %q then %q", f, expr, once, twice)
			}
		}
	}
}

func TestTrimParensKeepsSeparateGroups(t *testing.T) {
	if got := trimParens("(a) OR (b)"); got != "(a) OR (b)" {
		t.Errorf("%q", got)
	}
	if got := trimParens("((a OR b))"); got != "a OR b" {
		t.Errorf("%q", got)
	}
}

func TestTypeChangeRisk(t *testing.T) {
	cases := []struct {
		family   Family
		from, to string
		risk     string
	}{
		{Postgres, "varchar(10)", "varchar(20)", "SAFE"},
		{Postgres, "varchar(20)", "varchar(10)", "LOSSY"},
		{Postgres, "varchar(10)", "text", "SAFE"},
		{Postgres, "text", "varchar(10)", "LOSSY"},
		{Postgres, "varchar(10)", "integer", "LOSSY"},
		{Postgres, "numeric(10,2)", "numeric(12,2)", "SAFE"},
		{Postgres, "numeric(10,2)", "numeric(10,4)", "LOSSY"},
		{Postgres, "numeric(10,2)", "numeric(8,2)", "LOSSY"},
		{Postgres, "smallint", "integer", "SAFE"},
		{Postgres, "bigint", "smallint", "LOSSY"},
		{Postgres, "int unsigned", "int", "LOSSY"},
		{MSSQL, "nvarchar(50)", "nvarchar(max)", "SAFE"},
		{MSSQL, "nvarchar(10)", "varchar(10)", "LOSSY"},
		{MySQL, "varchar(1000)", "tinytext", "LOSSY"},
		{MySQL, "varchar(1000)", "text", "SAFE"},
		{Postgres, "real", "double precision", "SAFE"},
		{Postgres, "double precision", "real", "LOSSY"},
		{Postgres, "timestamp", "date", "LOSSY"},
	}
	for _, c := range cases {
		risk, _ := typeChange(c.family, c.from, c.to)
		if got := riskName(risk); got != c.risk {
			t.Errorf("%s -> %s: %s, want %s", c.from, c.to, got, c.risk)
		}
	}
}

func TestNormalizeKeepsLiteralsAndEnumValues(t *testing.T) {
	if got := normalizeType(MySQL, "ENUM('boolean','Bool_Flag')"); got != "enum('boolean','Bool_Flag')" {
		t.Errorf("enum: %q", got)
	}
	if got := normalizeType(Postgres, "integer[]"); got == normalizeType(Postgres, "integer") || got != "integer[]" {
		t.Errorf("array: %q", got)
	}
	for _, c := range []struct {
		family Family
		in     string
	}{{MySQL, "'Active'"}, {MSSQL, "('[Mixed] Case')"}} {
		in := c.in
		got := normalizeDefault(c.family, &in)
		want := strings.Trim(in, "()")
		if *got != want {
			t.Errorf("%s default %q became %q", c.family, in, *got)
		}
	}
	if a, b := "'Active'", "'active'"; equalOptional(normalizeDefault(MySQL, &a), normalizeDefault(MySQL, &b), false) {
		t.Error("literals that differ in case must differ")
	}
}
