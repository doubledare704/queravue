package querybuilder

import (
	"fmt"
	"math"
	"strconv"
	"strings"

	"google.golang.org/protobuf/proto"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

func (p *parser) parseGroupBy() ([]*queravuev1.SqlColumnRef, *queravuev1.QueryBuilderError) {
	p.pos++
	if !p.peek().isWord("BY") {
		return nil, parseError("expected BY after GROUP", p.curOffset())
	}
	p.pos++
	var cols []*queravuev1.SqlColumnRef
	for {
		tok := p.peek()
		if tok.isWord("ROLLUP") || tok.isWord("CUBE") || tok.isWord("GROUPING") {
			return nil, unsupportedError(fmt.Sprintf("GROUP BY %s is not supported", tok.up), tok.start)
		}
		if !tok.isIdent() || p.peekTokenIsPunct(1, "(") {
			return nil, unsupportedError("GROUP BY items must be column references", tok.start)
		}
		col, err := p.parseColumnRef()
		if err != nil {
			return nil, err
		}
		cols = append(cols, col)
		if !p.peek().isPunct(",") {
			break
		}
		p.pos++
	}
	return cols, nil
}

func (p *parser) parseOrderBy() ([]*queravuev1.SqlOrderTerm, *queravuev1.QueryBuilderError) {
	p.pos++
	if !p.peek().isWord("BY") {
		return nil, parseError("expected BY after ORDER", p.curOffset())
	}
	p.pos++

	if p.tryConsumeMssqlNullPaginationOrder() {
		return nil, nil
	}

	orderNullsSample := p.dialect.OrderTerm("x", false, sqldialect.NullsFirst)
	usesCaseNulls := strings.Contains(orderNullsSample, "CASE WHEN")
	usesIsNullPrefix := !usesCaseNulls && strings.Contains(orderNullsSample, "IS NULL")

	var terms []*queravuev1.SqlOrderTerm
	for {
		var term *queravuev1.SqlOrderTerm
		var err *queravuev1.QueryBuilderError
		switch {
		case usesCaseNulls && p.peek().isWord("CASE"):
			term, err = p.parseCaseNullOrderTerm()
		default:
			term, err = p.parseSingleOrderTerm(usesIsNullPrefix)
		}
		if err != nil {
			return nil, err
		}
		terms = append(terms, term)
		if !p.peek().isPunct(",") {
			break
		}
		p.pos++
	}
	return terms, nil
}

func (p *parser) tryConsumeMssqlNullPaginationOrder() bool {
	if !p.peek().isPunct("(") {
		return false
	}
	t1, ok1 := p.peekAt(1)
	t2, ok2 := p.peekAt(2)
	t3, ok3 := p.peekAt(3)
	if !ok1 || !ok2 || !ok3 || !t1.isWord("SELECT") || !t2.isWord("NULL") || !t3.isPunct(")") {
		return false
	}
	t4, ok4 := p.peekAt(4)
	if !ok4 || (!t4.isWord("OFFSET") && !t4.isWord("FETCH")) {
		return false
	}
	p.pos += 4
	return true
}

func (p *parser) parseCaseNullOrderTerm() (*queravuev1.SqlOrderTerm, *queravuev1.QueryBuilderError) {
	caseStart := p.peek().start
	p.pos++
	if !p.peek().isWord("WHEN") {
		return nil, unsupportedError("CASE expressions in ORDER BY are not supported", caseStart)
	}
	p.pos++
	expr1, err := p.parseOperand(true)
	if err != nil {
		return nil, err
	}
	if expr1.GetLiteral() != nil || !p.peek().isWord("IS") {
		return nil, unsupportedError("CASE expressions in ORDER BY are not supported", caseStart)
	}
	p.pos++
	if !p.peek().isWord("NULL") {
		return nil, unsupportedError("CASE expressions in ORDER BY are not supported", caseStart)
	}
	p.pos++
	if !p.peek().isWord("THEN") {
		return nil, unsupportedError("CASE expressions in ORDER BY are not supported", caseStart)
	}
	p.pos++
	thenTok := p.peek()
	if thenTok.kind != sqlsplit.TokenNumber || (thenTok.text != "0" && thenTok.text != "1") {
		return nil, unsupportedError("CASE expressions in ORDER BY are not supported", caseStart)
	}
	p.pos++
	if !p.peek().isWord("ELSE") {
		return nil, unsupportedError("CASE expressions in ORDER BY are not supported", caseStart)
	}
	p.pos++
	elseTok := p.peek()
	wantElse := "1"
	nulls := queravuev1.SqlNulls_SQL_NULLS_FIRST
	if thenTok.text == "1" {
		wantElse = "0"
		nulls = queravuev1.SqlNulls_SQL_NULLS_LAST
	}
	if elseTok.kind != sqlsplit.TokenNumber || elseTok.text != wantElse {
		return nil, unsupportedError("CASE expressions in ORDER BY are not supported", caseStart)
	}
	p.pos++
	if !p.peek().isWord("END") || !p.peekTokenIsPunct(1, ",") {
		return nil, unsupportedError("CASE expressions in ORDER BY are not supported", caseStart)
	}
	p.pos += 2

	expr2, err := p.parseOperand(true)
	if err != nil {
		return nil, err
	}
	if !proto.Equal(expr1, expr2) {
		return nil, unsupportedError("CASE expressions in ORDER BY are not supported", caseStart)
	}
	desc := p.parseSortDirection()
	return &queravuev1.SqlOrderTerm{
		Expression: expr1,
		Descending: desc,
		Nulls:      nulls,
	}, nil
}

func (p *parser) parseSingleOrderTerm(allowIsNullPrefix bool) (*queravuev1.SqlOrderTerm, *queravuev1.QueryBuilderError) {
	start := p.curOffset()
	expr, err := p.parseOperand(true)
	if err != nil {
		return nil, err
	}
	if expr.GetLiteral() != nil {
		return nil, unsupportedError("ORDER BY literal or column position is not supported", start)
	}

	if allowIsNullPrefix && p.peek().isWord("IS") {
		p.pos++
		if !p.peek().isWord("NULL") {
			return nil, unsupportedError("expressions in ORDER BY are not supported", start)
		}
		p.pos++
		nulls := queravuev1.SqlNulls_SQL_NULLS_LAST
		if p.peek().isWord("DESC") {
			nulls = queravuev1.SqlNulls_SQL_NULLS_FIRST
			p.pos++
		} else if p.peek().isWord("ASC") {
			p.pos++
		}
		if !p.peek().isPunct(",") {
			return nil, unsupportedError("expressions in ORDER BY are not supported", start)
		}
		p.pos++
		expr2, err := p.parseOperand(true)
		if err != nil {
			return nil, err
		}
		if !proto.Equal(expr, expr2) {
			return nil, unsupportedError("expressions in ORDER BY are not supported", start)
		}
		desc := p.parseSortDirection()
		return &queravuev1.SqlOrderTerm{
			Expression: expr,
			Descending: desc,
			Nulls:      nulls,
		}, nil
	}

	if isSelectExprOp(p.peek()) {
		return nil, unsupportedError("expressions in ORDER BY are not supported", p.peek().start)
	}

	desc := p.parseSortDirection()
	nulls := queravuev1.SqlNulls_SQL_NULLS_UNSPECIFIED
	if p.peek().isWord("NULLS") {
		p.pos++
		switch {
		case p.peek().isWord("FIRST"):
			nulls = queravuev1.SqlNulls_SQL_NULLS_FIRST
			p.pos++
		case p.peek().isWord("LAST"):
			nulls = queravuev1.SqlNulls_SQL_NULLS_LAST
			p.pos++
		default:
			return nil, parseError("expected FIRST or LAST after NULLS", p.curOffset())
		}
	}
	return &queravuev1.SqlOrderTerm{
		Expression: expr,
		Descending: desc,
		Nulls:      nulls,
	}, nil
}

func (p *parser) parseSortDirection() bool {
	if p.peek().isWord("DESC") {
		p.pos++
		return true
	}
	if p.peek().isWord("ASC") {
		p.pos++
	}
	return false
}

func (p *parser) parseLimitOffset() (limit, offset uint64, err *queravuev1.QueryBuilderError) {
	if p.peek().isWord("LIMIT") {
		p.pos++
		if p.peek().isWord("ALL") {
			return 0, 0, unsupportedError("LIMIT ALL is not supported", p.peek().start)
		}
		if p.peek().isPunct("-") {
			if next, ok := p.peekAt(1); ok && next.kind == sqlsplit.TokenNumber && next.text == "1" {
				p.pos += 2
				if p.peek().isWord("OFFSET") {
					p.pos++
					off, err := p.parseUint64()
					if err != nil {
						return 0, 0, err
					}
					return 0, off, nil
				}
				return 0, 0, nil
			}
		}
		limTok := p.peek()
		lim, err := p.parseUint64()
		if err != nil {
			return 0, 0, err
		}
		if lim == 0 {
			return 0, 0, unsupportedError("LIMIT 0 is not supported", limTok.start)
		}
		if p.peek().isPunct(",") {
			return 0, 0, unsupportedError("MySQL comma LIMIT syntax is not supported; use LIMIT ... OFFSET ...", p.peek().start)
		}
		limit = lim
		if p.peek().isWord("OFFSET") {
			p.pos++
			off, err := p.parseUint64()
			if err != nil {
				return 0, 0, err
			}
			offset = off
			if limit == math.MaxUint64 && p.lexer == sqlsplit.MySQL {
				limit = 0
			}
		}
		return limit, offset, nil
	}

	if p.peek().isWord("OFFSET") {
		p.pos++
		off, err := p.parseUint64()
		if err != nil {
			return 0, 0, err
		}
		offset = off
		if p.peek().isWord("ROW") || p.peek().isWord("ROWS") {
			p.pos++
		}
		if p.peek().isWord("LIMIT") {
			p.pos++
			limTok := p.peek()
			lim, err := p.parseUint64()
			if err != nil {
				return 0, 0, err
			}
			if lim == 0 {
				return 0, 0, unsupportedError("LIMIT 0 is not supported", limTok.start)
			}
			limit = lim
		}
	}

	if p.peek().isWord("FETCH") {
		lim, err := p.parseFetch()
		if err != nil {
			return 0, 0, err
		}
		limit = lim
	}
	return limit, offset, nil
}

func (p *parser) parseFetch() (uint64, *queravuev1.QueryBuilderError) {
	p.pos++
	if !p.peek().isWord("FIRST") && !p.peek().isWord("NEXT") {
		return 0, parseError("expected FIRST or NEXT after FETCH", p.curOffset())
	}
	p.pos++
	limTok := p.peek()
	lim, err := p.parseUint64()
	if err != nil {
		return 0, err
	}
	if lim == 0 {
		return 0, unsupportedError("FETCH 0 ROWS is not supported", limTok.start)
	}
	if p.peek().isWord("PERCENT") {
		return 0, unsupportedError("FETCH PERCENT is not supported", p.peek().start)
	}
	if !p.peek().isWord("ROW") && !p.peek().isWord("ROWS") {
		return 0, parseError("expected ROW or ROWS in FETCH clause", p.curOffset())
	}
	p.pos++
	if p.peek().isWord("WITH") {
		return 0, unsupportedError("FETCH WITH TIES is not supported", p.peek().start)
	}
	if !p.peek().isWord("ONLY") {
		return 0, parseError("expected ONLY in FETCH clause", p.curOffset())
	}
	p.pos++
	return lim, nil
}

func (p *parser) parseUint64() (uint64, *queravuev1.QueryBuilderError) {
	tok := p.peek()
	if tok.kind != sqlsplit.TokenNumber || strings.ContainsAny(tok.text, ".eE") {
		return 0, parseError("expected non-negative integer", p.curOffset())
	}
	v, err := strconv.ParseUint(tok.text, 10, 64)
	if err != nil {
		return 0, parseError("invalid integer", tok.start)
	}
	p.pos++
	return v, nil
}
