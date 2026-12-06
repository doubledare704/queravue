package schemadiff

import (
	"regexp"
	"strings"
)

// Normalize rewrites names that servers spell differently for the same
// meaning (types, defaults, check text) into one form, so equal structures
// compare equal. It is idempotent.
func Normalize(s *Snapshot) {
	for i := range s.Tables {
		t := &s.Tables[i]
		for j := range t.Columns {
			c := &t.Columns[j]
			c.TypeName = normalizeType(s.Family, c.TypeName)
			c.DefaultValue = normalizeDefault(s.Family, c.DefaultValue)
		}
		for j := range t.Checks {
			t.Checks[j].Expression = normalizeCheck(s.Family, t.Checks[j].Expression)
		}
		for j := range t.Indexes {
			ix := &t.Indexes[j]
			ix.Method = strings.ToLower(ix.Method)
			if ix.Method == "btree" || ix.Method == "nonclustered" {
				ix.Method = ""
			}
			ix.Predicate = normalizeCheck(s.Family, ix.Predicate)
		}
	}
}

var (
	spaces       = regexp.MustCompile(`\s+`)
	intWidth     = regexp.MustCompile(`^(tinyint|smallint|mediumint|int|bigint)\(\d+\)`)
	pgCast       = regexp.MustCompile(`::[a-z_ ]+(\(\d+(,\d+)?\))?(\[\])?$`)
	pgTypeAlias  = strings.NewReplacer("character varying", "varchar", "character", "char", "timestamp without time zone", "timestamp", "timestamp with time zone", "timestamptz", "time without time zone", "time", "time with time zone", "timetz")
	exactAliases = map[string]string{
		"int": "integer", "int4": "integer", "int8": "bigint", "int2": "smallint", "bool": "boolean",
		"float8": "double precision", "float4": "real", "decimal": "numeric", "serial": "integer", "bigserial": "bigint",
	}
)

func normalizeType(f Family, t string) string {
	t = strings.ToLower(strings.TrimSpace(spaces.ReplaceAllString(t, " ")))
	t = strings.NewReplacer("[", "", "]", "", "`", "", `"`, "").Replace(t)
	switch f {
	case Postgres:
		t = pgTypeAlias.Replace(t)
	case MySQL:
		if t != "tinyint(1)" {
			t = intWidth.ReplaceAllString(t, "$1")
		}
		t = strings.Replace(t, "integer", "int", 1)
		t = strings.ReplaceAll(t, "boolean", "tinyint(1)")
		t = strings.ReplaceAll(t, "bool", "tinyint(1)")
	case SQLite:
		t = strings.Replace(t, "integer", "int", 1)
	}
	base, rest, _ := strings.Cut(t, "(")
	base = strings.TrimSpace(base)
	if f == Postgres || f == MSSQL {
		if alias, ok := exactAliases[base]; ok {
			base = alias
		}
	}
	if rest != "" {
		return base + "(" + strings.ReplaceAll(rest, " ", "")
	}
	return base
}

func normalizeDefault(f Family, d *string) *string {
	if d == nil {
		return nil
	}
	v := strings.TrimSpace(*d)
	switch f {
	case Postgres:
		v = trimParens(pgCast.ReplaceAllString(v, ""))
	case MSSQL:
		v = strings.NewReplacer("[", "", "]", "").Replace(trimParens(v))
		v = trimParens(v)
	case MySQL:
		if strings.EqualFold(v, "null") {
			return nil
		}
		v = strings.TrimSuffix(strings.ToLower(v), "()")
		if len(v) >= 2 && v[0] == '\'' && v[len(v)-1] == '\'' {
			v = v[1 : len(v)-1]
		}
	case SQLite:
		v = trimParens(v)
	}
	if strings.EqualFold(v, "null") {
		return nil
	}
	return &v
}

func normalizeCheck(f Family, expr string) string {
	e := strings.TrimSpace(spaces.ReplaceAllString(expr, " "))
	if len(e) >= 5 && strings.EqualFold(e[:5], "check") {
		e = strings.TrimSpace(e[5:])
	}
	if f == MSSQL {
		e = strings.NewReplacer("[", "", "]", "").Replace(e)
	}
	if f == MySQL {
		e = strings.ReplaceAll(e, "`", "")
	}
	return trimParens(e)
}

// trimParens removes parentheses that wrap the whole text, as many times as they do.
func trimParens(s string) string {
	for len(s) >= 2 && s[0] == '(' && s[len(s)-1] == ')' && wraps(s) {
		s = strings.TrimSpace(s[1 : len(s)-1])
	}
	return s
}

func wraps(s string) bool {
	depth, quoted := 0, false
	for i := 0; i < len(s); i++ {
		switch c := s[i]; {
		case c == '\'':
			quoted = !quoted
		case quoted:
		case c == '(':
			depth++
		case c == ')':
			depth--
			if depth == 0 && i < len(s)-1 {
				return false
			}
		}
	}
	return depth == 0
}
