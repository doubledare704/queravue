package schemadiff

import "testing"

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
		{MySQL, "VARCHAR(255)", "varchar(255)", ptr("'a'"), ptr("a"), "mysql case and quoting"},
		{MySQL, "integer", "int", ptr("CURRENT_TIMESTAMP()"), ptr("current_timestamp"), "mysql integer and function"},
		{MSSQL, "[nvarchar](50)", "nvarchar(50)", ptr("((0))"), ptr("0"), "mssql brackets and parens"},
		{SQLite, "INTEGER", "int", ptr("(1)"), ptr("1"), "sqlite affinity"},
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
		from, to string
		risk     string
	}{
		{"varchar(10)", "varchar(20)", "SAFE"},
		{"varchar(20)", "varchar(10)", "LOSSY"},
		{"varchar(10)", "text", "SAFE"},
		{"text", "varchar(10)", "LOSSY"},
		{"varchar(10)", "integer", "LOSSY"},
		{"numeric(10,2)", "numeric(12,2)", "SAFE"},
		{"numeric(10,2)", "numeric(10,4)", "LOSSY"},
		{"numeric(10,2)", "numeric(8,2)", "LOSSY"},
		{"smallint", "integer", "SAFE"},
		{"bigint", "smallint", "LOSSY"},
		{"int unsigned", "int", "LOSSY"},
		{"nvarchar(50)", "nvarchar(max)", "SAFE"},
		{"real", "double precision", "SAFE"},
		{"double precision", "real", "LOSSY"},
		{"timestamp", "date", "LOSSY"},
	}
	for _, c := range cases {
		risk, _ := typeChange(c.from, c.to)
		if got := riskName(risk); got != c.risk {
			t.Errorf("%s -> %s: %s, want %s", c.from, c.to, got, c.risk)
		}
	}
}
