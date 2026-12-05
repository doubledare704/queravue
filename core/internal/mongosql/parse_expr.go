package mongosql

import (
	"fmt"
	"unicode/utf8"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

var aggregateNames = map[string]bool{"COUNT": true, "SUM": true, "AVG": true, "MIN": true, "MAX": true}

const maxExprDepth = 128

func (p *parser) enterExpr(offset int) *queravuev1.QueryBuilderError {
	if p.depth >= maxExprDepth {
		return parseError("expression nesting too deep", offset)
	}
	p.depth++
	return nil
}

func (p *parser) parseExpr() (expr, *queravuev1.QueryBuilderError) {
	if err := p.enterExpr(p.peek().start); err != nil {
		return nil, err
	}
	defer func() { p.depth-- }()
	return p.parseOr()
}

func (p *parser) parseOr() (expr, *queravuev1.QueryBuilderError) {
	return p.parseLogical("OR", false, p.parseAnd)
}

func (p *parser) parseAnd() (expr, *queravuev1.QueryBuilderError) {
	return p.parseLogical("AND", true, p.parseNot)
}

func (p *parser) parseLogical(keyword string, and bool, operand func() (expr, *queravuev1.QueryBuilderError)) (expr, *queravuev1.QueryBuilderError) {
	start := p.peek().start
	first, err := operand()
	if err != nil {
		return nil, err
	}
	if !p.peek().isWord(keyword) {
		return first, nil
	}
	node := logical{and: and, operands: []expr{first}, offset: start}
	for p.acceptWord(keyword) {
		next, err := operand()
		if err != nil {
			return nil, err
		}
		node.operands = append(node.operands, next)
	}
	return node, nil
}

func (p *parser) parseNot() (expr, *queravuev1.QueryBuilderError) {
	tok := p.peek()
	if !tok.isWord("NOT") {
		return p.parsePredicate()
	}
	if err := p.enterExpr(tok.start); err != nil {
		return nil, err
	}
	defer func() { p.depth-- }()
	p.pos++
	if p.peek().isWord("EXISTS") {
		return nil, unsupportedError("EXISTS subqueries are not supported", p.peek().start)
	}
	operand, err := p.parseNot()
	if err != nil {
		return nil, err
	}
	return negation{operand: operand, offset: tok.start}, nil
}

var comparisonOperators = map[string]string{"=": "=", "<>": "<>", "!=": "<>", "<": "<", "<=": "<=", ">": ">", ">=": ">="}

func (p *parser) parsePredicate() (expr, *queravuev1.QueryBuilderError) {
	start := p.peek().start
	left, err := p.parseAdditive()
	if err != nil {
		return nil, err
	}
	tok := p.peek()
	if op, ok := comparisonOperators[tok.text]; ok && tok.kind == sqlsplit.TokenPunct {
		p.pos++
		if next := p.peek(); next.isWord("ANY") || next.isWord("ALL") || next.isWord("SOME") {
			return nil, unsupportedError(next.up+" subqueries are not supported", next.start)
		}
		right, err := p.parseAdditive()
		if err != nil {
			return nil, err
		}
		return comparison{op: op, left: left, right: right, offset: start}, nil
	}
	if tok.isPunct("==") {
		return nil, parseError(`"==" is not SQL; use "="`, tok.start)
	}
	if tok.isWord("IS") {
		return p.parseIs(left, start)
	}
	negated := false
	if tok.isWord("NOT") {
		next := p.peekAt(1)
		if !next.isWord("IN") && !next.isWord("BETWEEN") && !next.isWord("LIKE") && !next.isWord("ILIKE") {
			return left, nil
		}
		negated = true
		p.pos++
		tok = p.peek()
	}
	switch {
	case tok.isWord("IN"):
		p.pos++
		return p.parseIn(left, negated, start)
	case tok.isWord("BETWEEN"):
		p.pos++
		return p.parseBetween(left, negated, start)
	case tok.isWord("LIKE"), tok.isWord("ILIKE"):
		p.pos++
		return p.parseLike(left, negated, tok.isWord("ILIKE"), start)
	case tok.isWord("SIMILAR"), tok.isWord("REGEXP"), tok.isWord("RLIKE"), tok.isPunct("~"):
		return nil, unsupportedError(fmt.Sprintf("%s is not supported; use LIKE", tok.text), tok.start)
	}
	return left, nil
}

func (p *parser) parseIs(left expr, start int) (expr, *queravuev1.QueryBuilderError) {
	p.pos++
	negated := p.acceptWord("NOT")
	tok := p.peek()
	if tok.isWord("NULL") {
		p.pos++
		return nullCheck{operand: left, negated: negated, offset: start}, nil
	}
	if p.atEnd() {
		return nil, p.unexpected("expected NULL")
	}
	return nil, unsupportedError(fmt.Sprintf("IS %s is not supported; only IS [NOT] NULL", tok.text), tok.start)
}

func (p *parser) parseIn(left expr, negated bool, start int) (expr, *queravuev1.QueryBuilderError) {
	if err := p.expectPunct("("); err != nil {
		return nil, err
	}
	if p.peek().isWord("SELECT") {
		return nil, unsupportedError("subqueries are not supported", p.peek().start)
	}
	if p.peek().isPunct(")") {
		return nil, parseError("IN needs at least one value", p.peek().start)
	}
	values, err := p.parseExprList()
	if err != nil {
		return nil, err
	}
	if err := p.expectPunct(")"); err != nil {
		return nil, err
	}
	return inList{operand: left, values: values, negated: negated, offset: start}, nil
}

func (p *parser) parseBetween(left expr, negated bool, start int) (expr, *queravuev1.QueryBuilderError) {
	if p.peek().isWord("SYMMETRIC") || p.peek().isWord("ASYMMETRIC") {
		return nil, unsupportedError("BETWEEN "+p.peek().up+" is not supported", p.peek().start)
	}
	low, err := p.parseAdditive()
	if err != nil {
		return nil, err
	}
	if err := p.expectWord("AND"); err != nil {
		return nil, err
	}
	high, err := p.parseAdditive()
	if err != nil {
		return nil, err
	}
	return between{operand: left, low: low, high: high, negated: negated, offset: start}, nil
}

func (p *parser) parseLike(left expr, negated, caseInsensitive bool, start int) (expr, *queravuev1.QueryBuilderError) {
	tok := p.peek()
	if tok.kind != sqlsplit.TokenString {
		if p.atEnd() {
			return nil, p.unexpected("expected a pattern")
		}
		return nil, unsupportedError("the LIKE pattern must be a string literal", tok.start)
	}
	p.pos++
	node := likeMatch{operand: left, pattern: tok.stringValue(), escape: '\\', caseInsensitive: caseInsensitive, negated: negated, offset: start}
	if escTok := p.peek(); escTok.isWord("ESCAPE") {
		p.pos++
		esc := p.peek()
		if esc.kind != sqlsplit.TokenString {
			return nil, p.unexpected("expected a one-character string after ESCAPE")
		}
		p.pos++
		value := esc.stringValue()
		switch utf8.RuneCountInString(value) {
		case 0:
			node.escape = 0
		case 1:
			node.escape, _ = utf8.DecodeRuneInString(value)
		default:
			return nil, parseError("ESCAPE needs a single character", esc.start)
		}
	}
	return node, nil
}

func (p *parser) parseAdditive() (expr, *queravuev1.QueryBuilderError) {
	return p.parseArithmetic(p.parseMultiplicative, "+", "-")
}

func (p *parser) parseMultiplicative() (expr, *queravuev1.QueryBuilderError) {
	return p.parseArithmetic(p.parseUnary, "*", "/")
}

func (p *parser) parseArithmetic(operand func() (expr, *queravuev1.QueryBuilderError), ops ...string) (expr, *queravuev1.QueryBuilderError) {
	start := p.peek().start
	left, err := operand()
	if err != nil {
		return nil, err
	}
	for {
		tok := p.peek()
		if tok.isPunct("%") || tok.isPunct("||") {
			return nil, unsupportedError(fmt.Sprintf("the %s operator is not supported", tok.text), tok.start)
		}
		if tok.kind != sqlsplit.TokenPunct || (tok.text != ops[0] && tok.text != ops[1]) {
			return left, nil
		}
		p.pos++
		right, err := operand()
		if err != nil {
			return nil, err
		}
		left = arithmetic{op: tok.text, left: left, right: right, offset: start}
	}
}

func (p *parser) parseUnary() (expr, *queravuev1.QueryBuilderError) {
	tok := p.peek()
	if (tok.isPunct("-") || tok.isPunct("+")) && p.peekAt(1).kind == sqlsplit.TokenNumber {
		p.pos++
		num := p.next()
		sign := ""
		if tok.text == "-" {
			sign = "-"
		}
		return p.numberLiteral(sign+num.text, tok.start)
	}
	if tok.isPunct("-") || tok.isPunct("+") {
		return nil, unsupportedError("unary "+tok.text+" is only supported on number literals", tok.start)
	}
	return p.parsePrimary()
}

func (p *parser) numberLiteral(text string, offset int) (expr, *queravuev1.QueryBuilderError) {
	v, err := relaxedNumber(text)
	if err != nil {
		return nil, parseError(err.Error(), offset)
	}
	return literal{value: v, offset: offset}, nil
}

func (p *parser) parsePrimary() (expr, *queravuev1.QueryBuilderError) {
	tok := p.peek()
	switch tok.kind {
	case sqlsplit.TokenString:
		p.pos++
		return literal{value: tok.stringValue(), offset: tok.start}, nil
	case sqlsplit.TokenNumber:
		p.pos++
		return p.numberLiteral(tok.text, tok.start)
	case sqlsplit.TokenQuotedIdent:
		return p.parseFieldRef()
	case sqlsplit.TokenWord:
		return p.parseWord()
	}
	switch {
	case tok.isPunct("("):
		return p.parseParenthesized()
	case tok.isPunct("?"), tok.isPunct("$"), tok.isPunct(":"), tok.isPunct("@"):
		return nil, unsupportedError("parameter placeholders are not supported", tok.start)
	}
	return nil, p.unexpected("expected an expression")
}

func (p *parser) parseParenthesized() (expr, *queravuev1.QueryBuilderError) {
	p.pos++
	if p.peek().isWord("SELECT") {
		return nil, unsupportedError("subqueries are not supported", p.peek().start)
	}
	inner, err := p.parseExpr()
	if err != nil {
		return nil, err
	}
	if p.peek().isPunct(",") {
		return nil, unsupportedError("row values are not supported", p.peek().start)
	}
	if err := p.expectPunct(")"); err != nil {
		return nil, err
	}
	return inner, nil
}

func (p *parser) parseWord() (expr, *queravuev1.QueryBuilderError) {
	tok := p.peek()
	next := p.peekAt(1)
	switch tok.up {
	case "TRUE", "FALSE":
		p.pos++
		return literal{value: tok.up == "TRUE", offset: tok.start}, nil
	case "NULL":
		p.pos++
		return literal{isNull: true, offset: tok.start}, nil
	case "CASE", "CAST", "EXISTS", "INTERVAL":
		return nil, unsupportedError(tok.up+" is not supported", tok.start)
	case "DATE", "TIMESTAMP":
		if next.kind == sqlsplit.TokenString {
			return p.parseDateLiteral()
		}
	}
	if next.isPunct("(") {
		switch {
		case tok.up == "OBJECTID" || tok.up == "NUMBERLONG" || tok.up == "NUMBERDECIMAL":
			return p.parseTypedCall()
		case aggregateNames[tok.up]:
			return p.parseAggregate()
		}
		return nil, unsupportedError(fmt.Sprintf("function %s is not supported", tok.text), tok.start)
	}
	if reservedWords[tok.up] {
		return nil, p.unexpected("expected an expression")
	}
	return p.parseFieldRef()
}

func (p *parser) parseFieldRef() (expr, *queravuev1.QueryBuilderError) {
	ref := fieldRef{offset: p.peek().start}
	for {
		tok := p.peek()
		if !tok.isIdent() {
			return nil, p.unexpected("expected a field name")
		}
		p.pos++
		ref.parts = append(ref.parts, tok.identName())
		if !p.peek().isPunct(".") {
			return ref, nil
		}
		p.pos++
	}
}

func (p *parser) parseDateLiteral() (expr, *queravuev1.QueryBuilderError) {
	kw := p.next()
	str := p.next()
	var (
		v   any
		err error
	)
	if kw.up == "DATE" {
		v, err = dateLiteral(str.stringValue())
	} else {
		v, err = timestampLiteral(str.stringValue())
	}
	if err != nil {
		return nil, parseError(err.Error(), str.start)
	}
	return literal{value: v, offset: kw.start}, nil
}

func (p *parser) parseTypedCall() (expr, *queravuev1.QueryBuilderError) {
	fn := p.next()
	p.pos++
	arg := p.peek()
	text := ""
	switch {
	case arg.kind == sqlsplit.TokenString:
		text = arg.stringValue()
		p.pos++
	case fn.up != "OBJECTID" && arg.kind == sqlsplit.TokenNumber:
		text = arg.text
		p.pos++
	case fn.up != "OBJECTID" && arg.isPunct("-") && p.peekAt(1).kind == sqlsplit.TokenNumber:
		p.pos++
		text = "-" + p.next().text
	default:
		return nil, p.unexpected(fmt.Sprintf("%s needs a literal argument", fn.up))
	}
	if err := p.expectPunct(")"); err != nil {
		return nil, err
	}
	var (
		v   any
		err error
	)
	switch fn.up {
	case "OBJECTID":
		v, err = objectID(text)
	case "NUMBERLONG":
		v, err = numberLong(text)
	default:
		v, err = numberDecimal(text)
	}
	if err != nil {
		return nil, parseError(err.Error(), arg.start)
	}
	return literal{value: v, offset: fn.start}, nil
}

func (p *parser) parseAggregate() (expr, *queravuev1.QueryBuilderError) {
	fn := p.next()
	p.pos++
	call := aggregateCall{name: fn.up, offset: fn.start}
	if p.acceptPunct("*") {
		if fn.up != "COUNT" {
			return nil, parseError(fn.up+"(*) is not valid; only COUNT(*)", fn.start)
		}
		call.star = true
	} else {
		call.distinct = p.acceptWord("DISTINCT")
		arg, err := p.parseExpr()
		if err != nil {
			return nil, err
		}
		call.arg = arg
	}
	if err := p.expectPunct(")"); err != nil {
		return nil, err
	}
	if p.peek().isWord("OVER") {
		return nil, unsupportedError("window functions are not supported", p.peek().start)
	}
	if p.peek().isWord("FILTER") && p.peekAt(1).isPunct("(") {
		return nil, unsupportedError("aggregate FILTER clauses are not supported", p.peek().start)
	}
	return call, nil
}
