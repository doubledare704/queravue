package querybuilder

import (
	"fmt"
	"strconv"
	"strings"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

func (p *parser) parseOperand(allowAgg bool) (*queravuev1.SqlOperand, *queravuev1.QueryBuilderError) {
	if p.atEnd() {
		return nil, parseError("expected operand", p.eofOffset())
	}
	tok := p.peek()

	if tok.isPunct("(") {
		if t1, ok := p.peekAt(1); ok && (t1.isWord("SELECT") || t1.isWord("WITH")) {
			return nil, unsupportedError("subqueries are not supported", tok.start)
		}
		return nil, unsupportedError("parenthesized expressions in operands are not supported", tok.start)
	}
	if tok.isWord("CASE") || tok.isWord("CAST") {
		return nil, unsupportedError(fmt.Sprintf("%s expressions are not supported", tok.up), tok.start)
	}
	if tok.isWord("NULL") {
		p.pos++
		return literalOperand(&queravuev1.SqlLiteral{
			Value: &queravuev1.SqlLiteral_NullValue{NullValue: true},
		}), nil
	}
	if tok.isWord("TRUE") || tok.isWord("FALSE") {
		p.pos++
		return literalOperand(&queravuev1.SqlLiteral{
			Value: &queravuev1.SqlLiteral_BoolValue{BoolValue: tok.up == "TRUE"},
		}), nil
	}
	if tok.kind == sqlsplit.TokenString {
		p.pos++
		return literalOperand(&queravuev1.SqlLiteral{
			Value: &queravuev1.SqlLiteral_StringValue{StringValue: p.unquoteString(tok.text)},
		}), nil
	}
	if tok.kind == sqlsplit.TokenNumber {
		p.pos++
		lit, err := parseNumberLiteral(tok.text, false, tok.start)
		if err != nil {
			return nil, err
		}
		return literalOperand(lit), nil
	}
	if tok.isPunct("-") || tok.isPunct("+") {
		t1, ok := p.peekAt(1)
		if !ok || t1.kind != sqlsplit.TokenNumber {
			return nil, parseError("expected number after unary sign", tok.start)
		}
		neg := tok.isPunct("-")
		p.pos += 2
		lit, err := parseNumberLiteral(t1.text, neg, tok.start)
		if err != nil {
			return nil, err
		}
		return literalOperand(lit), nil
	}

	if _, ok := parseAggregateKeyword(tok); ok && p.peekTokenIsPunct(1, "(") {
		if !allowAgg {
			return nil, unsupportedError("aggregate functions are not allowed in this clause", tok.start)
		}
		agg, err := p.parseAggregateExpr()
		if err != nil {
			return nil, err
		}
		return &queravuev1.SqlOperand{
			Kind: &queravuev1.SqlOperand_Aggregate{Aggregate: agg},
		}, nil
	}

	if tok.isIdent() && p.peekTokenIsPunct(1, "(") {
		return nil, unsupportedError(fmt.Sprintf("function %s is not supported", tok.text), tok.start)
	}

	if tok.isIdent() {
		col, err := p.parseColumnRef()
		if err != nil {
			return nil, err
		}
		return &queravuev1.SqlOperand{
			Kind: &queravuev1.SqlOperand_Column{Column: col},
		}, nil
	}

	return nil, parseError(fmt.Sprintf("unexpected token %q", tok.text), tok.start)
}

func literalOperand(lit *queravuev1.SqlLiteral) *queravuev1.SqlOperand {
	return &queravuev1.SqlOperand{Kind: &queravuev1.SqlOperand_Literal{Literal: lit}}
}

func parseNumberLiteral(raw string, neg bool, offset int) (*queravuev1.SqlLiteral, *queravuev1.QueryBuilderError) {
	numStr := raw
	if neg {
		numStr = "-" + raw
	}
	if strings.ContainsAny(raw, ".eE") {
		f, err := strconv.ParseFloat(numStr, 64)
		if err != nil {
			return nil, parseError("invalid floating point literal", offset)
		}
		return &queravuev1.SqlLiteral{
			Value: &queravuev1.SqlLiteral_DoubleValue{DoubleValue: f},
		}, nil
	}
	n, err := strconv.ParseInt(numStr, 10, 64)
	if err != nil {
		return nil, parseError("invalid integer literal", offset)
	}
	return &queravuev1.SqlLiteral{
		Value: &queravuev1.SqlLiteral_IntValue{IntValue: n},
	}, nil
}

func (p *parser) parseColumnRef() (*queravuev1.SqlColumnRef, *queravuev1.QueryBuilderError) {
	first := p.peek()
	if !first.isIdent() {
		return nil, parseError("expected column name", p.curOffset())
	}
	p.pos++
	if !p.peek().isPunct(".") {
		return &queravuev1.SqlColumnRef{Column: p.unquote(first)}, nil
	}
	p.pos++
	second := p.peek()
	if !second.isIdent() {
		return nil, parseError("expected column name after '.'", p.curOffset())
	}
	p.pos++
	if p.peek().isPunct(".") {
		return nil, unsupportedError("three-part column names are not supported", p.peek().start)
	}
	return &queravuev1.SqlColumnRef{
		TableAlias: p.unquote(first),
		Column:     p.unquote(second),
	}, nil
}

func parseAggregateKeyword(tok token) (queravuev1.SqlAggregate, bool) {
	if tok.kind != sqlsplit.TokenWord {
		return 0, false
	}
	switch tok.up {
	case "COUNT":
		return queravuev1.SqlAggregate_SQL_AGGREGATE_COUNT, true
	case "SUM":
		return queravuev1.SqlAggregate_SQL_AGGREGATE_SUM, true
	case "AVG":
		return queravuev1.SqlAggregate_SQL_AGGREGATE_AVG, true
	case "MIN":
		return queravuev1.SqlAggregate_SQL_AGGREGATE_MIN, true
	case "MAX":
		return queravuev1.SqlAggregate_SQL_AGGREGATE_MAX, true
	}
	return 0, false
}

func (p *parser) parseAggregateExpr() (*queravuev1.SqlAggregateExpr, *queravuev1.QueryBuilderError) {
	fnTok := p.peek()
	fn, ok := parseAggregateKeyword(fnTok)
	if !ok {
		return nil, unsupportedError(fmt.Sprintf("function %s is not supported", fnTok.text), fnTok.start)
	}
	p.pos++
	if !p.peek().isPunct("(") {
		return nil, parseError("expected '(' after aggregate function", p.curOffset())
	}
	p.pos++

	distinct := false
	if p.peek().isWord("DISTINCT") {
		distinct = true
		p.pos++
	}

	var col *queravuev1.SqlColumnRef
	if p.peek().isPunct("*") {
		if fn != queravuev1.SqlAggregate_SQL_AGGREGATE_COUNT || distinct {
			return nil, unsupportedError("only COUNT(*) supports '*'", p.peek().start)
		}
		p.pos++
		col = &queravuev1.SqlColumnRef{}
	} else {
		if !p.peek().isIdent() || p.peekTokenIsPunct(1, "(") {
			return nil, unsupportedError("aggregate arguments must be column references", p.curOffset())
		}
		var err *queravuev1.QueryBuilderError
		col, err = p.parseColumnRef()
		if err != nil {
			return nil, err
		}
	}
	if !p.peek().isPunct(")") {
		return nil, unsupportedError("complex aggregate arguments are not supported", p.curOffset())
	}
	p.pos++
	return &queravuev1.SqlAggregateExpr{
		Function: fn,
		Column:   col,
		Distinct: distinct,
	}, nil
}
