package datacompare

import (
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func (s *sqlSide) tableName() string {
	ref := s.Table
	schemaName := ref.GetSchema()
	if schemaName == "" && s.Dialect.ID() == "mysql" {
		schemaName = ref.GetDatabase()
	}
	return s.Dialect.QualifyTableIn(ref.GetDatabase(), schemaName, ref.GetTable())
}

func (s *sqlSide) selectList() string {
	quoted := make([]string, len(s.names))
	for i, name := range s.names {
		quoted[i] = s.Dialect.QuoteIdent(name)
	}
	return "SELECT " + strings.Join(quoted, ", ") + " FROM " + s.tableName()
}

type placeholders struct {
	side   *sqlSide
	params []engine.Value
}

func (p *placeholders) next(v engine.Value) string {
	p.params = append(p.params, v)
	return p.side.Dialect.Placeholder(len(p.params))
}

// selectRows reads rows with lower < key <= upper (nil bounds are open) in key order.
func (s *sqlSide) selectRows(lower, upper []engine.Value, limit uint64) (string, []engine.Value) {
	binds := &placeholders{side: s}
	var conditions []string
	if lower != nil {
		conditions = append(conditions, s.beyond(binds, lower, ">", false))
	}
	if upper != nil {
		conditions = append(conditions, s.beyond(binds, upper, "<", true))
	}
	sql := s.selectList()
	if len(conditions) > 0 {
		sql += " WHERE " + strings.Join(conditions, " AND ")
	}
	terms := make([]string, len(s.keyNames))
	for i, name := range s.keyNames {
		terms[i] = s.Dialect.OrderTerm(s.Dialect.QuoteIdent(name), false, 0)
	}
	sql += " ORDER BY " + strings.Join(terms, ", ")
	if limit > 0 {
		sql, _ = s.Dialect.Paginate(sql, limit, true)
	}
	return sql, binds.params
}

// beyond expands a row-value comparison, which SQL Server lacks, into ORed prefix-equal terms.
// A leading bound on the first key column is added so planners can use it as an index range.
func (s *sqlSide) beyond(binds *placeholders, bound []engine.Value, operator string, orEqual bool) string {
	first := s.Dialect.QuoteIdent(s.keyNames[0])
	if len(bound) == 1 {
		if orEqual {
			operator += "="
		}
		return "(" + first + " " + operator + " " + binds.next(bound[0]) + ")"
	}
	leading := "(" + first + " " + operator + "= " + binds.next(bound[0]) + " AND "
	var terms []string
	for i := range bound {
		var parts []string
		for j := 0; j < i; j++ {
			parts = append(parts, s.Dialect.QuoteIdent(s.keyNames[j])+" = "+binds.next(bound[j]))
		}
		parts = append(parts, s.Dialect.QuoteIdent(s.keyNames[i])+" "+operator+" "+binds.next(bound[i]))
		terms = append(terms, "("+strings.Join(parts, " AND ")+")")
	}
	if orEqual {
		terms = append(terms, s.equalsKey(binds, bound))
	}
	return leading + "(" + strings.Join(terms, " OR ") + "))"
}

func (s *sqlSide) equalsKey(binds *placeholders, key []engine.Value) string {
	parts := make([]string, len(key))
	for i, value := range key {
		parts[i] = s.Dialect.QuoteIdent(s.keyNames[i]) + " = " + binds.next(value)
	}
	return "(" + strings.Join(parts, " AND ") + ")"
}

func (s *sqlSide) selectKeys(keys [][]engine.Value) (string, []engine.Value) {
	binds := &placeholders{side: s}
	terms := make([]string, len(keys))
	for i, key := range keys {
		terms[i] = s.equalsKey(binds, key)
	}
	return s.selectList() + " WHERE " + strings.Join(terms, " OR "), binds.params
}

func (s *sqlSide) selectKeysLocked(keys [][]engine.Value) (string, []engine.Value) {
	binds := &placeholders{side: s}
	terms := make([]string, len(keys))
	for i, key := range keys {
		terms[i] = s.equalsKey(binds, key)
	}
	where := " WHERE " + strings.Join(terms, " OR ")
	switch s.Dialect.ID() {
	case "mssql":
		return s.selectList() + " WITH (UPDLOCK, HOLDLOCK)" + where, binds.params
	case "postgres", "mysql", "oracle":
		return s.selectList() + where + " FOR UPDATE", binds.params
	default:
		return s.selectList() + where, binds.params
	}
}
