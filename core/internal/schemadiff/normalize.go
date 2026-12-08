package schemadiff

import (
	"regexp"
	"strings"
)

// Normalize rewrites names that servers spell differently for the same
// meaning (types, defaults, check text) into one form, so equal structures
// compare equal. It is idempotent.
func Normalize(s *Snapshot) {
	if s.Family == Mongo {
		normalizeMongo(s)
		return
	}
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
	pgCast       = regexp.MustCompile(`::[a-z_ ]+(\(\d+(,\d+)?\))?(\[\])*$`)
	pgZone       = regexp.MustCompile(`^(timestamp|time)(\(\d+\))? (with|without) time zone$`)
	mysqlNow     = regexp.MustCompile(`(?i)^current_timestamp(\(\d*\))?$`)
	pgTypeAlias  = strings.NewReplacer("character varying", "varchar", "character", "char")
	exactAliases = map[string]string{
		"int": "integer", "int4": "integer", "int8": "bigint", "int2": "smallint", "bool": "boolean",
		"float8": "double precision", "float4": "real", "decimal": "numeric",
	}
)

func normalizeType(f Family, t string) string {
	t = strings.TrimSpace(spaces.ReplaceAllString(t, " "))
	if kw, rest, ok := strings.Cut(t, "("); ok && (strings.EqualFold(kw, "enum") || strings.EqualFold(kw, "set")) {
		return strings.ToLower(kw) + "(" + rest
	}
	t = strings.ToLower(t)
	switch f {
	case MSSQL:
		t = strings.NewReplacer("[", "", "]", "").Replace(t)
	case SQLite:
		t = strings.NewReplacer("[", "", "]", "", "`", "", `"`, "").Replace(t)
	case Postgres:
		t = pgZone.ReplaceAllStringFunc(t, func(m string) string {
			g := pgZone.FindStringSubmatch(m)
			if g[3] == "with" {
				return g[1] + "tz" + g[2]
			}
			return g[1] + g[2]
		})
		t = pgTypeAlias.Replace(t)
	case MySQL:
		if t != "tinyint(1)" {
			t = intWidth.ReplaceAllString(t, "$1")
		}
		t = strings.Replace(t, "integer", "int", 1)
		if t == "bool" || t == "boolean" {
			t = "tinyint(1)"
		}
	}
	base, rest, _ := strings.Cut(t, "(")
	base = strings.TrimSpace(base)
	if f == Postgres || f == MSSQL {
		bare := strings.TrimRight(base, "[]")
		if alias, ok := exactAliases[bare]; ok {
			base = alias + base[len(bare):]
		}
	}
	if rest != "" {
		return base + "(" + strings.ReplaceAll(rest, " ", "")
	}
	return base
}

// normalizeDefault keeps the text a valid SQL expression: it drops casts,
// wrapping parentheses and the spelling of NULL, never the case or quotes of literals.
func normalizeDefault(f Family, d *string) *string {
	if d == nil {
		return nil
	}
	v := strings.TrimSpace(*d)
	switch f {
	case Postgres:
		v = trimParens(pgCast.ReplaceAllString(trimParens(v), ""))
	case MSSQL:
		v = trimParens(trimParens(removeOutsideQuotes(v, "[]")))
	case MySQL:
		if mysqlNow.MatchString(v) {
			v = "CURRENT_TIMESTAMP" + strings.Replace(v[len("current_timestamp"):], "()", "", 1)
		}
	case SQLite:
		v = trimParens(v)
	}
	if strings.EqualFold(v, "null") {
		return nil
	}
	return &v
}

func removeOutsideQuotes(s, chars string) string {
	var b strings.Builder
	quoted := false
	for _, r := range s {
		if r == '\'' {
			quoted = !quoted
		}
		if quoted || !strings.ContainsRune(chars, r) {
			b.WriteRune(r)
		}
	}
	return b.String()
}

func normalizeCheck(f Family, expr string) string {
	e := strings.TrimSpace(spaces.ReplaceAllString(expr, " "))
	if len(e) >= 5 && strings.EqualFold(e[:5], "check") {
		e = strings.TrimSpace(e[5:])
	}
	switch f {
	case MSSQL:
		e = removeOutsideQuotes(e, "[]")
	case MySQL:
		e = removeOutsideQuotes(e, "`")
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
