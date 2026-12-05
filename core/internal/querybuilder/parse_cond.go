package querybuilder

import (
	"fmt"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

func (p *parser) parseCondition(allowAgg bool) (*queravuev1.SqlCondition, *queravuev1.QueryBuilderError) {
	return p.parseOr(allowAgg)
}

func (p *parser) parseOr(allowAgg bool) (*queravuev1.SqlCondition, *queravuev1.QueryBuilderError) {
	first, err := p.parseAnd(allowAgg)
	if err != nil {
		return nil, err
	}
	children := []*queravuev1.SqlCondition{first}
	for p.peek().isWord("OR") {
		p.pos++
		next, err := p.parseAnd(allowAgg)
		if err != nil {
			return nil, err
		}
		children = append(children, next)
	}
	if len(children) == 1 {
		return first, nil
	}
	return &queravuev1.SqlCondition{
		Node: &queravuev1.SqlCondition_Group{
			Group: &queravuev1.SqlConditionGroup{
				Op:       queravuev1.SqlBoolOp_SQL_BOOL_OP_OR,
				Children: children,
			},
		},
	}, nil
}

func (p *parser) parseAnd(allowAgg bool) (*queravuev1.SqlCondition, *queravuev1.QueryBuilderError) {
	first, err := p.parseNot(allowAgg)
	if err != nil {
		return nil, err
	}
	children := []*queravuev1.SqlCondition{first}
	for p.peek().isWord("AND") {
		p.pos++
		next, err := p.parseNot(allowAgg)
		if err != nil {
			return nil, err
		}
		children = append(children, next)
	}
	if len(children) == 1 {
		return first, nil
	}
	return &queravuev1.SqlCondition{
		Node: &queravuev1.SqlCondition_Group{
			Group: &queravuev1.SqlConditionGroup{
				Op:       queravuev1.SqlBoolOp_SQL_BOOL_OP_AND,
				Children: children,
			},
		},
	}, nil
}

func (p *parser) parseNot(allowAgg bool) (*queravuev1.SqlCondition, *queravuev1.QueryBuilderError) {
	if p.peek().isWord("NOT") {
		p.pos++
		inner, err := p.parseNot(allowAgg)
		if err != nil {
			return nil, err
		}
		negateCondition(inner)
		return inner, nil
	}
	return p.parsePrimaryCondition(allowAgg)
}

func (p *parser) parsePrimaryCondition(allowAgg bool) (*queravuev1.SqlCondition, *queravuev1.QueryBuilderError) {
	if p.atEnd() {
		return nil, parseError("expected condition", p.eofOffset())
	}
	if p.peek().isPunct("(") {
		p.pos++
		if p.peek().isWord("SELECT") || p.peek().isWord("WITH") {
			return nil, unsupportedError("subqueries are not supported", p.peek().start)
		}
		inner, err := p.parseCondition(allowAgg)
		if err != nil {
			return nil, err
		}
		if p.peek().isPunct(",") {
			return nil, unsupportedError("tuple expressions are not supported", p.peek().start)
		}
		if !p.peek().isPunct(")") {
			return nil, parseError("expected ')'", p.curOffset())
		}
		p.pos++
		return inner, nil
	}
	if p.peek().isWord("EXISTS") {
		return nil, unsupportedError("EXISTS subqueries are not supported", p.peek().start)
	}
	return p.parseComparison(allowAgg)
}

func (p *parser) parseComparison(allowAgg bool) (*queravuev1.SqlCondition, *queravuev1.QueryBuilderError) {
	leftStart := p.curOffset()
	left, err := p.parseOperand(allowAgg)
	if err != nil {
		return nil, err
	}
	if p.atEnd() {
		return nil, unsupportedError("expected comparison operator", leftStart)
	}

	tok := p.peek()
	cmp := &queravuev1.SqlComparison{Left: left}

	switch {
	case tok.isWord("IS"):
		p.pos++
		if p.peek().isWord("NOT") {
			cmp.Negated = true
			p.pos++
		}
		if p.peek().isWord("NULL") {
			p.pos++
			cmp.Op = queravuev1.SqlOperator_SQL_OPERATOR_IS_NULL
			return wrapComparison(cmp), nil
		}
		return nil, unsupportedError("only IS NULL / IS NOT NULL is supported", p.curOffset())

	case tok.isWord("NOT"):
		cmp.Negated = true
		p.pos++
		if p.atEnd() {
			return nil, parseError("expected IN, LIKE, or BETWEEN after NOT", p.eofOffset())
		}
		switch {
		case p.peek().isWord("IN"):
			return p.finishIn(cmp, allowAgg)
		case p.peek().isWord("LIKE"):
			return p.finishLike(cmp, allowAgg)
		case p.peek().isWord("BETWEEN"):
			return p.finishBetween(cmp, allowAgg)
		default:
			return nil, unsupportedError(fmt.Sprintf("unsupported NOT %s operator", p.peek().text), p.peek().start)
		}

	case tok.isWord("IN"):
		return p.finishIn(cmp, allowAgg)

	case tok.isWord("LIKE"):
		return p.finishLike(cmp, allowAgg)

	case tok.isWord("BETWEEN"):
		return p.finishBetween(cmp, allowAgg)

	case tok.isWord("ILIKE") || tok.isWord("SIMILAR") || tok.isWord("REGEXP") || tok.isWord("RLIKE") || tok.isWord("MATCH"):
		return nil, unsupportedError(fmt.Sprintf("operator %s is not supported", tok.up), tok.start)

	default:
		op, width, ok := p.matchComparisonPunct()
		if !ok {
			if tok.isPunct("+") || tok.isPunct("-") || tok.isPunct("*") || tok.isPunct("/") || tok.isPunct("%") || tok.isPunct("|") || tok.isPunct(":") {
				return nil, unsupportedError("arithmetic and expression operators are not supported", tok.start)
			}
			return nil, unsupportedError(fmt.Sprintf("expected comparison operator, got %q", tok.text), tok.start)
		}
		p.pos += width
		if p.peek().isWord("ANY") || p.peek().isWord("ALL") || p.peek().isWord("SOME") {
			return nil, unsupportedError("quantified comparisons are not supported", p.peek().start)
		}
		right, err := p.parseOperand(allowAgg)
		if err != nil {
			return nil, err
		}
		cmp.Op = op
		cmp.Operands = []*queravuev1.SqlOperand{right}
		return wrapComparison(cmp), nil
	}
}

func wrapComparison(cmp *queravuev1.SqlComparison) *queravuev1.SqlCondition {
	return &queravuev1.SqlCondition{
		Node: &queravuev1.SqlCondition_Comparison{Comparison: cmp},
	}
}

func (p *parser) finishIn(cmp *queravuev1.SqlComparison, allowAgg bool) (*queravuev1.SqlCondition, *queravuev1.QueryBuilderError) {
	p.pos++
	if !p.peek().isPunct("(") {
		return nil, parseError("expected '(' after IN", p.curOffset())
	}
	p.pos++
	if p.peek().isWord("SELECT") || p.peek().isWord("WITH") {
		return nil, unsupportedError("subqueries in IN are not supported", p.peek().start)
	}
	if p.peek().isPunct(")") {
		return nil, parseError("IN list cannot be empty", p.peek().start)
	}
	var ops []*queravuev1.SqlOperand
	for {
		op, err := p.parseOperand(allowAgg)
		if err != nil {
			return nil, err
		}
		ops = append(ops, op)
		if !p.peek().isPunct(",") {
			break
		}
		p.pos++
	}
	if !p.peek().isPunct(")") {
		return nil, parseError("expected ')' after IN list", p.curOffset())
	}
	p.pos++
	cmp.Op = queravuev1.SqlOperator_SQL_OPERATOR_IN
	cmp.Operands = ops
	return wrapComparison(cmp), nil
}

func (p *parser) finishLike(cmp *queravuev1.SqlComparison, allowAgg bool) (*queravuev1.SqlCondition, *queravuev1.QueryBuilderError) {
	p.pos++
	pat, err := p.parseOperand(allowAgg)
	if err != nil {
		return nil, err
	}
	if p.peek().isWord("ESCAPE") {
		return nil, unsupportedError("LIKE ESCAPE is not supported", p.peek().start)
	}
	cmp.Op = queravuev1.SqlOperator_SQL_OPERATOR_LIKE
	cmp.Operands = []*queravuev1.SqlOperand{pat}
	return wrapComparison(cmp), nil
}

func (p *parser) finishBetween(cmp *queravuev1.SqlComparison, allowAgg bool) (*queravuev1.SqlCondition, *queravuev1.QueryBuilderError) {
	p.pos++
	low, err := p.parseOperand(allowAgg)
	if err != nil {
		return nil, err
	}
	if !p.peek().isWord("AND") {
		return nil, parseError("expected AND in BETWEEN", p.curOffset())
	}
	p.pos++
	high, err := p.parseOperand(allowAgg)
	if err != nil {
		return nil, err
	}
	cmp.Op = queravuev1.SqlOperator_SQL_OPERATOR_BETWEEN
	cmp.Operands = []*queravuev1.SqlOperand{low, high}
	return wrapComparison(cmp), nil
}

func (p *parser) matchComparisonPunct() (queravuev1.SqlOperator, int, bool) {
	t0 := p.peek()
	if t0.kind != sqlsplit.TokenPunct {
		return 0, 0, false
	}
	t1, has1 := p.peekAt(1)
	adjacent := has1 && t1.kind == sqlsplit.TokenPunct && t0.end == t1.start
	switch t0.text {
	case "=":
		return queravuev1.SqlOperator_SQL_OPERATOR_EQ, 1, true
	case "<":
		if adjacent && t1.text == ">" {
			return queravuev1.SqlOperator_SQL_OPERATOR_NE, 2, true
		}
		if adjacent && t1.text == "=" {
			return queravuev1.SqlOperator_SQL_OPERATOR_LE, 2, true
		}
		return queravuev1.SqlOperator_SQL_OPERATOR_LT, 1, true
	case ">":
		if adjacent && t1.text == "=" {
			return queravuev1.SqlOperator_SQL_OPERATOR_GE, 2, true
		}
		return queravuev1.SqlOperator_SQL_OPERATOR_GT, 1, true
	case "!":
		if adjacent && t1.text == "=" {
			return queravuev1.SqlOperator_SQL_OPERATOR_NE, 2, true
		}
	}
	return 0, 0, false
}
