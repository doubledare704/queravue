package querybuilder

import (
	"fmt"

	"google.golang.org/protobuf/proto"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

// Parse parses one SELECT statement in dialect d into a normalized SqlQueryModel.
func Parse(d sqldialect.Dialect, sql string) (*queravuev1.SqlQueryModel, bool, *queravuev1.QueryBuilderError) {
	if d == nil {
		return nil, false, notSQLError()
	}
	toks, commentsDropped, err := lexTokens(d.Lexer(), sql)
	if err != nil {
		return nil, commentsDropped, err
	}
	if len(toks) == 0 {
		return nil, commentsDropped, parseError("empty SQL statement", 0)
	}
	if toks[len(toks)-1].isPunct(";") {
		toks = toks[:len(toks)-1]
	}
	for _, tok := range toks {
		if tok.isPunct(";") {
			return nil, commentsDropped, unsupportedError("multiple statements are not supported", tok.start)
		}
	}
	if len(toks) == 0 {
		return nil, commentsDropped, parseError("empty SQL statement", 0)
	}
	p := &parser{dialect: d, lexer: d.Lexer(), sql: sql, toks: toks}
	model, err := p.parseQuery()
	if err != nil {
		return nil, commentsDropped, err
	}
	return Normalize(d, model), commentsDropped, nil
}

type parser struct {
	dialect sqldialect.Dialect
	lexer   sqlsplit.Dialect
	sql     string
	toks    []token
	pos     int
}

func (p *parser) atEnd() bool { return p.pos >= len(p.toks) }

func (p *parser) peek() token {
	if p.pos >= len(p.toks) {
		return token{}
	}
	return p.toks[p.pos]
}

func (p *parser) peekAt(offset int) (token, bool) {
	idx := p.pos + offset
	if idx < 0 || idx >= len(p.toks) {
		return token{}, false
	}
	return p.toks[idx], true
}

func (p *parser) peekTokenIsPunct(offset int, punct string) bool {
	t, ok := p.peekAt(offset)
	return ok && t.isPunct(punct)
}

func (p *parser) eofOffset() int { return len(p.sql) }

func (p *parser) curOffset() int {
	if p.atEnd() {
		return p.eofOffset()
	}
	return p.peek().start
}

func (p *parser) parseQuery() (*queravuev1.SqlQueryModel, *queravuev1.QueryBuilderError) {
	first := p.peek()
	if !first.isWord("SELECT") {
		return nil, unsupportedError("only single SELECT statements are supported", first.start)
	}
	p.pos++

	model := &queravuev1.SqlQueryModel{}
	if p.peek().isWord("DISTINCT") {
		p.pos++
		if p.peek().isWord("ON") {
			return nil, unsupportedError("DISTINCT ON is not supported", p.peek().start)
		}
		model.Distinct = true
	} else if p.peek().isWord("ALL") {
		return nil, unsupportedError("SELECT ALL is not supported", p.peek().start)
	}
	if p.peek().isWord("TOP") {
		return nil, unsupportedError("SELECT TOP is not supported; use LIMIT or OFFSET/FETCH", p.peek().start)
	}

	items, err := p.parseSelectList()
	if err != nil {
		return nil, err
	}
	model.Select = items

	if p.peek().isWord("INTO") {
		return nil, unsupportedError("SELECT INTO is not supported", p.peek().start)
	}
	if p.atEnd() {
		return nil, unsupportedError("SELECT without FROM is not supported", p.eofOffset())
	}
	if !p.peek().isWord("FROM") {
		return nil, unsupportedError(fmt.Sprintf("expected FROM, got %q", p.peek().text), p.curOffset())
	}
	p.pos++

	from, err := p.parseTableRef()
	if err != nil {
		return nil, err
	}
	model.From = from

	if p.peek().isPunct(",") {
		return nil, unsupportedError("comma joins are not supported; use explicit JOIN ... ON", p.peek().start)
	}

	joins, err := p.parseJoins()
	if err != nil {
		return nil, err
	}
	model.Joins = joins

	if p.peek().isWord("WHERE") {
		p.pos++
		where, err := p.parseCondition(false)
		if err != nil {
			return nil, err
		}
		model.Where = where
	}

	if p.peek().isWord("GROUP") {
		groupBy, err := p.parseGroupBy()
		if err != nil {
			return nil, err
		}
		model.GroupBy = groupBy
	}

	if p.peek().isWord("HAVING") {
		p.pos++
		having, err := p.parseCondition(true)
		if err != nil {
			return nil, err
		}
		model.Having = having
	}

	if p.peek().isWord("ORDER") {
		orderBy, err := p.parseOrderBy()
		if err != nil {
			return nil, err
		}
		model.OrderBy = orderBy
	}

	limit, offset, err := p.parseLimitOffset()
	if err != nil {
		return nil, err
	}
	if limit > 0 {
		model.Limit = proto.Uint64(limit)
	}
	if offset > 0 {
		model.Offset = proto.Uint64(offset)
	}

	if !p.atEnd() {
		rem := p.peek()
		return nil, unsupportedError(fmt.Sprintf("unsupported trailing SQL %q", rem.text), rem.start)
	}
	return model, nil
}

func (p *parser) parseSelectList() ([]*queravuev1.SqlSelectItem, *queravuev1.QueryBuilderError) {
	if p.atEnd() || p.peek().isWord("FROM") {
		return nil, parseError("expected select expression", p.curOffset())
	}
	var items []*queravuev1.SqlSelectItem
	for {
		item, err := p.parseSelectItem()
		if err != nil {
			return nil, err
		}
		items = append(items, item)
		if !p.peek().isPunct(",") {
			break
		}
		p.pos++
		if p.atEnd() || p.peek().isWord("FROM") {
			return nil, parseError("expected select expression after ','", p.curOffset())
		}
	}
	return items, nil
}

func (p *parser) parseSelectItem() (*queravuev1.SqlSelectItem, *queravuev1.QueryBuilderError) {
	tok := p.peek()
	if tok.isPunct("*") {
		p.pos++
		if p.peek().isWord("AS") || isImplicitAlias(p.peek()) {
			return nil, unsupportedError("wildcard select item cannot have an alias", p.peek().start)
		}
		return &queravuev1.SqlSelectItem{
			Expression: &queravuev1.SqlSelectItem_Column{Column: &queravuev1.SqlColumnRef{}},
		}, nil
	}

	if !tok.isIdent() {
		return nil, unsupportedError("unsupported expression in SELECT list", tok.start)
	}

	if _, ok := parseAggregateKeyword(tok); ok && p.peekTokenIsPunct(1, "(") {
		agg, err := p.parseAggregateExpr()
		if err != nil {
			return nil, err
		}
		if p.peek().isWord("OVER") || p.peek().isWord("FILTER") {
			return nil, unsupportedError("window and filter clauses on aggregates are not supported", p.peek().start)
		}
		if isSelectExprOp(p.peek()) {
			return nil, unsupportedError("expressions in SELECT list are not supported", p.peek().start)
		}
		alias, err := p.parseOptionalAlias(selectTerminators)
		if err != nil {
			return nil, err
		}
		return &queravuev1.SqlSelectItem{
			Expression: &queravuev1.SqlSelectItem_Aggregate{Aggregate: agg},
			Alias:      alias,
		}, nil
	}

	if p.peekTokenIsPunct(1, "(") {
		return nil, unsupportedError(fmt.Sprintf("function %s is not supported", tok.text), tok.start)
	}

	if tok.kind == sqlsplit.TokenWord && (tok.up == "CASE" || tok.up == "EXISTS" || tok.up == "TRUE" || tok.up == "FALSE" || tok.up == "NULL") {
		return nil, unsupportedError(fmt.Sprintf("unsupported expression %s in SELECT list", tok.text), tok.start)
	}

	if p.peekTokenIsPunct(1, ".") {
		if t2, ok := p.peekAt(2); ok && t2.isPunct("*") {
			tableAlias := p.unquote(tok)
			p.pos += 3
			if p.peek().isWord("AS") || isImplicitAlias(p.peek()) {
				return nil, unsupportedError("wildcard select item cannot have an alias", p.peek().start)
			}
			return &queravuev1.SqlSelectItem{
				Expression: &queravuev1.SqlSelectItem_Column{
					Column: &queravuev1.SqlColumnRef{TableAlias: tableAlias},
				},
			}, nil
		}
	}

	col, err := p.parseColumnRef()
	if err != nil {
		return nil, err
	}
	if isSelectExprOp(p.peek()) {
		return nil, unsupportedError("expressions in SELECT list are not supported", p.peek().start)
	}
	alias, err := p.parseOptionalAlias(selectTerminators)
	if err != nil {
		return nil, err
	}
	return &queravuev1.SqlSelectItem{
		Expression: &queravuev1.SqlSelectItem_Column{Column: col},
		Alias:      alias,
	}, nil
}

func isSelectExprOp(tok token) bool {
	if tok.kind == sqlsplit.TokenPunct {
		switch tok.text {
		case "+", "-", "*", "/", "%", "|", "&", "^", ":", "=", "<", ">", "!":
			return true
		}
	}
	return tok.kind == sqlsplit.TokenWord && (tok.up == "AND" || tok.up == "OR" || tok.up == "IS" || tok.up == "IN" || tok.up == "LIKE" || tok.up == "BETWEEN")
}

func (p *parser) parseOptionalAlias(terminators map[string]bool) (string, *queravuev1.QueryBuilderError) {
	if p.peek().isWord("AS") {
		p.pos++
		if p.atEnd() || !p.peek().isIdent() {
			return "", parseError("expected alias after AS", p.curOffset())
		}
		alias := p.unquote(p.peek())
		p.pos++
		return alias, nil
	}
	tok := p.peek()
	if tok.kind == sqlsplit.TokenQuotedIdent {
		p.pos++
		return p.unquote(tok), nil
	}
	if tok.kind == sqlsplit.TokenWord && !terminators[tok.up] && !clauseKeywords[tok.up] {
		p.pos++
		return tok.text, nil
	}
	return "", nil
}

func isImplicitAlias(tok token) bool {
	if tok.kind == sqlsplit.TokenQuotedIdent {
		return true
	}
	return tok.kind == sqlsplit.TokenWord && !selectTerminators[tok.up] && !clauseKeywords[tok.up]
}

var selectTerminators = map[string]bool{
	"FROM": true, "INTO": true, "WHERE": true, "GROUP": true, "HAVING": true,
	"ORDER": true, "LIMIT": true, "OFFSET": true, "FETCH": true,
	"UNION": true, "INTERSECT": true, "EXCEPT": true, "MINUS": true,
}

var tableTerminators = map[string]bool{
	"JOIN": true, "INNER": true, "LEFT": true, "RIGHT": true, "FULL": true,
	"CROSS": true, "NATURAL": true, "STRAIGHT_JOIN": true, "LATERAL": true,
	"ON": true, "USING": true, "WHERE": true, "GROUP": true, "HAVING": true,
	"ORDER": true, "LIMIT": true, "OFFSET": true, "FETCH": true,
	"UNION": true, "INTERSECT": true, "EXCEPT": true, "MINUS": true,
	"WITH": true, "FOR": true, "WINDOW": true, "QUALIFY": true,
	"SETTINGS": true, "FORMAT": true, "SAMPLE": true, "PREWHERE": true,
}

var clauseKeywords = map[string]bool{
	"SELECT": true, "FROM": true, "WHERE": true, "JOIN": true, "INNER": true,
	"LEFT": true, "RIGHT": true, "FULL": true, "OUTER": true, "CROSS": true,
	"NATURAL": true, "ON": true, "USING": true, "GROUP": true, "BY": true,
	"HAVING": true, "ORDER": true, "LIMIT": true, "OFFSET": true, "FETCH": true,
	"UNION": true, "INTERSECT": true, "EXCEPT": true, "MINUS": true, "FOR": true,
	"WINDOW": true, "QUALIFY": true, "INTO": true, "AS": true,
}

func (p *parser) parseTableRef() (*queravuev1.SqlTableRef, *queravuev1.QueryBuilderError) {
	if p.atEnd() {
		return nil, parseError("expected table name", p.eofOffset())
	}
	if p.peek().isPunct("(") {
		return nil, unsupportedError("subqueries and parenthesized table expressions are not supported", p.peek().start)
	}
	if p.peek().isWord("LATERAL") {
		return nil, unsupportedError("LATERAL tables are not supported", p.peek().start)
	}
	first := p.peek()
	if !first.isIdent() {
		return nil, parseError("expected table name", first.start)
	}
	p.pos++
	ref := &queravuev1.SqlTableRef{}
	if p.peek().isPunct(".") {
		p.pos++
		if p.atEnd() || !p.peek().isIdent() {
			return nil, parseError("expected table name after '.'", p.curOffset())
		}
		ref.Schema = p.unquote(first)
		ref.Table = p.unquote(p.peek())
		p.pos++
		if p.peek().isPunct(".") {
			return nil, unsupportedError("three-part table names are not supported", p.peek().start)
		}
	} else {
		ref.Table = p.unquote(first)
	}
	if p.peek().isWord("WITH") {
		return nil, unsupportedError("table hints are not supported", p.peek().start)
	}
	alias, err := p.parseOptionalAlias(tableTerminators)
	if err != nil {
		return nil, err
	}
	ref.Alias = alias
	if p.peek().isWord("WITH") {
		return nil, unsupportedError("table hints are not supported", p.peek().start)
	}
	return ref, nil
}

func (p *parser) parseJoins() ([]*queravuev1.SqlJoin, *queravuev1.QueryBuilderError) {
	var joins []*queravuev1.SqlJoin
	for !p.atEnd() {
		tok := p.peek()
		var kind queravuev1.SqlJoinKind
		switch {
		case tok.isWord("CROSS") || tok.isWord("NATURAL") || tok.isWord("STRAIGHT_JOIN"):
			return nil, unsupportedError(fmt.Sprintf("%s JOIN is not supported", tok.up), tok.start)
		case tok.isWord("JOIN"):
			kind = queravuev1.SqlJoinKind_SQL_JOIN_KIND_INNER
			p.pos++
		case tok.isWord("INNER"):
			kind = queravuev1.SqlJoinKind_SQL_JOIN_KIND_INNER
			p.pos++
			if !p.peek().isWord("JOIN") {
				return nil, parseError("expected JOIN after INNER", p.curOffset())
			}
			p.pos++
		case tok.isWord("LEFT"):
			kind = queravuev1.SqlJoinKind_SQL_JOIN_KIND_LEFT
			p.pos++
			if p.peek().isWord("OUTER") {
				p.pos++
			}
			if !p.peek().isWord("JOIN") {
				return nil, parseError("expected JOIN after LEFT", p.curOffset())
			}
			p.pos++
		case tok.isWord("RIGHT"):
			kind = queravuev1.SqlJoinKind_SQL_JOIN_KIND_RIGHT
			p.pos++
			if p.peek().isWord("OUTER") {
				p.pos++
			}
			if !p.peek().isWord("JOIN") {
				return nil, parseError("expected JOIN after RIGHT", p.curOffset())
			}
			p.pos++
		case tok.isWord("FULL"):
			kind = queravuev1.SqlJoinKind_SQL_JOIN_KIND_FULL
			p.pos++
			if p.peek().isWord("OUTER") {
				p.pos++
			}
			if !p.peek().isWord("JOIN") {
				return nil, parseError("expected JOIN after FULL", p.curOffset())
			}
			p.pos++
		default:
			return joins, nil
		}

		tbl, err := p.parseTableRef()
		if err != nil {
			return nil, err
		}
		if p.peek().isWord("USING") {
			return nil, unsupportedError("JOIN USING is not supported; use ON", p.peek().start)
		}
		if !p.peek().isWord("ON") {
			return nil, parseError("expected ON condition after JOIN table", p.curOffset())
		}
		p.pos++
		onCond, err := p.parseCondition(false)
		if err != nil {
			return nil, err
		}
		joins = append(joins, &queravuev1.SqlJoin{
			Kind:  kind,
			Table: tbl,
			On:    onCond,
		})
	}
	return joins, nil
}
