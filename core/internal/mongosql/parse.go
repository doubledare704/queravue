package mongosql

import (
	"fmt"
	"strconv"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

var writeStatements = map[string]bool{
	"INSERT": true, "UPDATE": true, "DELETE": true, "MERGE": true, "REPLACE": true, "UPSERT": true,
	"CREATE": true, "DROP": true, "ALTER": true, "TRUNCATE": true, "RENAME": true, "GRANT": true, "REVOKE": true,
}

var reservedWords = map[string]bool{
	"SELECT": true, "DISTINCT": true, "ALL": true, "FROM": true, "WHERE": true, "GROUP": true, "BY": true,
	"HAVING": true, "ORDER": true, "LIMIT": true, "OFFSET": true, "FETCH": true, "FOR": true, "WINDOW": true,
	"UNION": true, "INTERSECT": true, "EXCEPT": true, "MINUS": true, "INTO": true,
	"JOIN": true, "INNER": true, "LEFT": true, "RIGHT": true, "FULL": true, "OUTER": true, "CROSS": true,
	"NATURAL": true, "LATERAL": true, "ON": true, "USING": true, "AS": true,
	"AND": true, "OR": true, "NOT": true, "IN": true, "IS": true, "LIKE": true, "ILIKE": true, "BETWEEN": true,
	"ESCAPE": true, "ASC": true, "DESC": true, "NULLS": true, "NULL": true, "TRUE": true, "FALSE": true,
	"CASE": true, "WHEN": true, "THEN": true, "ELSE": true, "END": true, "EXISTS": true, "OVER": true,
	"SIMILAR": true, "REGEXP": true, "RLIKE": true,
}

type parser struct {
	sql   string
	toks  []token
	pos   int
	depth int
}

func parse(sql string) (*statement, *queravuev1.QueryBuilderError) {
	toks, err := lex(sql)
	if err != nil {
		return nil, err
	}
	if len(toks) > 0 && toks[len(toks)-1].isPunct(";") {
		toks = toks[:len(toks)-1]
	}
	if len(toks) == 0 {
		return nil, parseError("empty SQL statement", 0)
	}
	for _, tok := range toks {
		if tok.isPunct(";") {
			return nil, unsupportedError("multiple statements are not supported", tok.start)
		}
	}
	p := &parser{sql: sql, toks: toks}
	return p.parseStatement()
}

func (p *parser) atEnd() bool { return p.pos >= len(p.toks) }

func (p *parser) peek() token {
	if p.atEnd() {
		return token{start: len(p.sql), end: len(p.sql)}
	}
	return p.toks[p.pos]
}

func (p *parser) peekAt(n int) token {
	if p.pos+n >= len(p.toks) {
		return token{start: len(p.sql), end: len(p.sql)}
	}
	return p.toks[p.pos+n]
}

func (p *parser) next() token {
	tok := p.peek()
	if !p.atEnd() {
		p.pos++
	}
	return tok
}

func (p *parser) acceptWord(w string) bool {
	if p.peek().isWord(w) {
		p.pos++
		return true
	}
	return false
}

func (p *parser) acceptPunct(s string) bool {
	if p.peek().isPunct(s) {
		p.pos++
		return true
	}
	return false
}

func (p *parser) expectWord(w string) *queravuev1.QueryBuilderError {
	if p.acceptWord(w) {
		return nil
	}
	return p.unexpected("expected " + w)
}

func (p *parser) expectPunct(s string) *queravuev1.QueryBuilderError {
	if p.acceptPunct(s) {
		return nil
	}
	return p.unexpected(fmt.Sprintf("expected %q", s))
}

func (p *parser) unexpected(want string) *queravuev1.QueryBuilderError {
	if p.atEnd() {
		return parseError(want+", got end of statement", len(p.sql))
	}
	return parseError(fmt.Sprintf("%s, got %q", want, p.peek().text), p.peek().start)
}

func (p *parser) parseStatement() (*statement, *queravuev1.QueryBuilderError) {
	first := p.peek()
	switch {
	case first.isWord("SELECT"):
	case first.isWord("WITH"):
		return nil, unsupportedError("WITH (common table expressions) is not supported", first.start)
	case first.isPunct("("):
		return nil, unsupportedError("a parenthesized query is not supported", first.start)
	case first.kind == sqlsplit.TokenWord && writeStatements[first.up]:
		return nil, unsupportedError(fmt.Sprintf("SQL mode is read-only: %s is not supported", first.up), first.start)
	default:
		return nil, unsupportedError("only a single SELECT statement is supported", first.start)
	}
	p.pos++

	st := &statement{}
	if tok := p.peek(); tok.isWord("DISTINCT") {
		p.pos++
		if p.peek().isWord("ON") {
			return nil, unsupportedError("DISTINCT ON is not supported", p.peek().start)
		}
		st.distinct, st.distinctOffset = true, tok.start
	} else {
		p.acceptWord("ALL")
	}
	if p.peek().isWord("TOP") {
		return nil, unsupportedError("SELECT TOP is not supported; use LIMIT", p.peek().start)
	}

	items, err := p.parseSelectList()
	if err != nil {
		return nil, err
	}
	st.items = items

	if p.peek().isWord("INTO") {
		return nil, unsupportedError("SELECT INTO is not supported", p.peek().start)
	}
	if p.atEnd() {
		return nil, unsupportedError("SELECT without FROM is not supported", len(p.sql))
	}
	if err := p.expectWord("FROM"); err != nil {
		return nil, err
	}
	if st.from, err = p.parseTableRef(); err != nil {
		return nil, err
	}
	if p.peek().isPunct(",") {
		return nil, unsupportedError("comma joins are not supported; use JOIN ... ON", p.peek().start)
	}
	if st.joins, err = p.parseJoins(); err != nil {
		return nil, err
	}
	if p.acceptWord("WHERE") {
		if st.where, err = p.parseExpr(); err != nil {
			return nil, err
		}
	}
	if tok := p.peek(); tok.isWord("GROUP") {
		p.pos++
		if err := p.expectWord("BY"); err != nil {
			return nil, err
		}
		st.groupByOffset = tok.start
		if st.groupBy, err = p.parseExprList(); err != nil {
			return nil, err
		}
	}
	if tok := p.peek(); tok.isWord("HAVING") {
		p.pos++
		st.havingOffset = tok.start
		if st.having, err = p.parseExpr(); err != nil {
			return nil, err
		}
	}
	if p.acceptWord("ORDER") {
		if err := p.expectWord("BY"); err != nil {
			return nil, err
		}
		if st.orderBy, err = p.parseOrderBy(); err != nil {
			return nil, err
		}
	}
	if err := p.parseLimitOffset(st); err != nil {
		return nil, err
	}
	return st, p.parseTrailing()
}

func (p *parser) parseTrailing() *queravuev1.QueryBuilderError {
	if p.atEnd() {
		return nil
	}
	tok := p.peek()
	switch tok.up {
	case "UNION", "INTERSECT", "EXCEPT", "MINUS":
		return unsupportedError(tok.up+" is not supported", tok.start)
	case "FOR":
		return unsupportedError("locking clauses (FOR ...) are not supported", tok.start)
	case "FETCH":
		return unsupportedError("FETCH is not supported; use LIMIT", tok.start)
	case "WINDOW":
		return unsupportedError("window functions are not supported", tok.start)
	case "GROUP", "HAVING", "WHERE", "ORDER", "LIMIT", "OFFSET":
		return parseError(tok.up+" is out of order", tok.start)
	}
	return p.unexpected("unexpected text after the statement")
}

func (p *parser) parseSelectList() ([]selectItem, *queravuev1.QueryBuilderError) {
	var items []selectItem
	for {
		item, err := p.parseSelectItem()
		if err != nil {
			return nil, err
		}
		items = append(items, item)
		if !p.acceptPunct(",") {
			return items, nil
		}
	}
}

func (p *parser) parseSelectItem() (selectItem, *queravuev1.QueryBuilderError) {
	start := p.peek()
	if p.acceptPunct("*") {
		return selectItem{star: true, offset: start.start}, nil
	}
	if qualifier, ok := p.qualifiedStar(); ok {
		return selectItem{star: true, expr: qualifier, offset: start.start}, nil
	}
	if start.isWord("FROM") || p.atEnd() {
		return selectItem{}, p.unexpected("expected a column")
	}
	e, err := p.parseExpr()
	if err != nil {
		return selectItem{}, err
	}
	alias, err := p.parseAlias()
	if err != nil {
		return selectItem{}, err
	}
	return selectItem{expr: e, alias: alias, offset: start.start}, nil
}

func (p *parser) qualifiedStar() (fieldRef, bool) {
	save := p.pos
	ref := fieldRef{offset: p.peek().start}
	for p.peek().isIdent() && p.peekAt(1).isPunct(".") {
		ref.parts = append(ref.parts, p.next().identName())
		p.pos++
		if p.acceptPunct("*") {
			return ref, true
		}
	}
	p.pos = save
	return fieldRef{}, false
}

func (p *parser) parseAlias() (string, *queravuev1.QueryBuilderError) {
	if p.acceptWord("AS") {
		if !p.peek().isIdent() {
			return "", p.unexpected("expected an alias")
		}
		return p.next().identName(), nil
	}
	tok := p.peek()
	if tok.kind == sqlsplit.TokenQuotedIdent || tok.kind == sqlsplit.TokenWord && !reservedWords[tok.up] {
		p.pos++
		return tok.identName(), nil
	}
	return "", nil
}

func (p *parser) parseTableRef() (tableRef, *queravuev1.QueryBuilderError) {
	tok := p.peek()
	if tok.isPunct("(") {
		return tableRef{}, unsupportedError("subqueries are not supported", tok.start)
	}
	if !tok.isIdent() || tok.kind == sqlsplit.TokenWord && reservedWords[tok.up] {
		return tableRef{}, p.unexpected("expected a collection name")
	}
	if p.peekAt(1).isPunct("(") {
		return tableRef{}, unsupportedError("table functions are not supported", tok.start)
	}
	ref := tableRef{name: p.next().identName(), offset: tok.start}
	for p.acceptPunct(".") {
		if !p.peek().isIdent() {
			return tableRef{}, p.unexpected("expected a collection name")
		}
		ref.name += "." + p.next().identName()
	}
	alias, err := p.parseAlias()
	if err != nil {
		return tableRef{}, err
	}
	ref.alias = alias
	return ref, nil
}

func (p *parser) parseJoins() ([]join, *queravuev1.QueryBuilderError) {
	var joins []join
	for {
		tok := p.peek()
		var kind joinKind
		switch {
		case tok.isWord("JOIN"):
			kind = joinInner
		case tok.isWord("INNER") && p.peekAt(1).isWord("JOIN"):
			kind = joinInner
			p.pos++
		case tok.isWord("LEFT"):
			kind = joinLeft
			p.pos++
			p.acceptWord("OUTER")
			if !p.peek().isWord("JOIN") {
				return nil, p.unexpected("expected JOIN")
			}
		case tok.isWord("RIGHT"), tok.isWord("FULL"), tok.isWord("CROSS"), tok.isWord("NATURAL"):
			return nil, unsupportedError(tok.up+" JOIN is not supported; use INNER or LEFT JOIN", tok.start)
		default:
			return joins, nil
		}
		p.pos++
		table, err := p.parseTableRef()
		if err != nil {
			return nil, err
		}
		if p.peek().isWord("USING") {
			return nil, unsupportedError("JOIN ... USING is not supported; use ON", p.peek().start)
		}
		if err := p.expectWord("ON"); err != nil {
			return nil, err
		}
		on, err := p.parseExpr()
		if err != nil {
			return nil, err
		}
		joins = append(joins, join{kind: kind, table: table, on: on, offset: tok.start})
	}
}

func (p *parser) parseExprList() ([]expr, *queravuev1.QueryBuilderError) {
	var list []expr
	for {
		e, err := p.parseExpr()
		if err != nil {
			return nil, err
		}
		list = append(list, e)
		if !p.acceptPunct(",") {
			return list, nil
		}
	}
}

func (p *parser) parseOrderBy() ([]orderItem, *queravuev1.QueryBuilderError) {
	var items []orderItem
	for {
		start := p.peek().start
		e, err := p.parseExpr()
		if err != nil {
			return nil, err
		}
		item := orderItem{expr: e, offset: start}
		if p.acceptWord("DESC") {
			item.descending = true
		} else {
			p.acceptWord("ASC")
		}
		if p.peek().isWord("NULLS") {
			return nil, unsupportedError("NULLS FIRST/LAST is not supported; MongoDB sorts null and missing values first", p.peek().start)
		}
		items = append(items, item)
		if !p.acceptPunct(",") {
			return items, nil
		}
	}
}

func (p *parser) parseLimitOffset(st *statement) *queravuev1.QueryBuilderError {
	seenLimit, seenOffset := false, false
	for {
		tok := p.peek()
		switch {
		case tok.isWord("LIMIT") && !seenLimit:
			p.pos++
			seenLimit = true
			if p.peek().isWord("ALL") {
				return unsupportedError("LIMIT ALL is not supported; leave LIMIT out", p.peek().start)
			}
			first, err := p.parseCount()
			if err != nil {
				return err
			}
			if p.acceptPunct(",") {
				if seenOffset {
					return parseError("OFFSET given twice", tok.start)
				}
				seenOffset = true
				st.offset = first
				if first, err = p.parseCount(); err != nil {
					return err
				}
			}
			st.limit, st.limitOffset = &first, tok.start
		case tok.isWord("OFFSET") && !seenOffset:
			p.pos++
			seenOffset = true
			n, err := p.parseCount()
			if err != nil {
				return err
			}
			st.offset = n
			if !p.acceptWord("ROWS") {
				p.acceptWord("ROW")
			}
		default:
			return nil
		}
	}
}

func (p *parser) parseCount() (uint64, *queravuev1.QueryBuilderError) {
	tok := p.peek()
	if tok.kind != sqlsplit.TokenNumber || !isIntegerText(tok.text) {
		if tok.isPunct("?") || tok.isPunct("$") || tok.isPunct(":") || tok.isPunct("@") {
			return 0, unsupportedError("parameter placeholders are not supported", tok.start)
		}
		return 0, p.unexpected("expected a non-negative integer")
	}
	p.pos++
	n, err := strconv.ParseInt(tok.text, 10, 64)
	if err != nil {
		return 0, parseError(fmt.Sprintf("%s does not fit in 64 bits", tok.text), tok.start)
	}
	return uint64(n), nil //nolint:gosec // ParseInt of digits only is non-negative
}
