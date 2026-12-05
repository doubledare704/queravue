// Package format rewrites SQL layout for the editor (ADR 0015). It changes
// only whitespace and keyword case; any statement it cannot handle with that
// guarantee is returned unchanged.
package format

import (
	"fmt"
	"strings"

	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

// KeywordCase selects how keywords are written.
type KeywordCase int

// Keyword cases; the zero value is upper case.
const (
	CaseUpper KeywordCase = iota
	CaseLower
	CasePreserve
)

// CommaStyle selects where commas go in lists that span lines.
type CommaStyle int

// Comma styles; the zero value is trailing.
const (
	CommaTrailing CommaStyle = iota
	CommaLeading
)

// Options control the layout. Zero values pick the defaults.
type Options struct {
	KeywordCase  KeywordCase
	IndentWidth  int
	CommaStyle   CommaStyle
	MaxLineWidth int
}

func (o Options) normalized() Options {
	if o.IndentWidth == 0 {
		o.IndentWidth = 2
	}
	o.IndentWidth = min(max(o.IndentWidth, 1), 8)
	if o.MaxLineWidth == 0 {
		o.MaxLineWidth = 100
	}
	o.MaxLineWidth = min(max(o.MaxLineWidth, 40), 400)
	return o
}

// SyntaxError reports text the lexer cannot close, at a byte offset.
type SyntaxError struct {
	Offset  int
	Message string
}

func (e *SyntaxError) Error() string {
	return fmt.Sprintf("format: %s at byte %d", e.Message, e.Offset)
}

// Format formats every statement in text. Statements that are not plain
// SELECT, INSERT, UPDATE, DELETE, VALUES or WITH queries, and statements whose
// formatting would break an invariant, are returned as they were.
func Format(d sqlsplit.Dialect, text string, opts Options) (string, error) {
	tokens := sqlsplit.Tokenize(d, text)
	if err := checkTerminated(d, text, tokens); err != nil {
		return "", err
	}
	opts = opts.normalized()
	var b strings.Builder
	prev, tokCursor := 0, 0
	for _, r := range sqlsplit.Split(d, text) {
		b.WriteString(text[prev:r.Start])
		stmt := text[r.Start:r.End]
		if sub, ok := sliceTokens(tokens, r.Start, r.End, &tokCursor); ok {
			b.WriteString(formatStatementTokens(d, text, sub, stmt, opts))
		} else {
			b.WriteString(formatStatement(d, stmt, opts))
		}
		prev = r.End
	}
	b.WriteString(text[prev:])
	return b.String(), nil
}

func sliceTokens(tokens []sqlsplit.Token, start, end int, cursor *int) ([]sqlsplit.Token, bool) {
	i := *cursor
	for i < len(tokens) && tokens[i].End <= start {
		i++
	}
	if i < len(tokens) && tokens[i].Start < start {
		return nil, false
	}
	lo := i
	for i < len(tokens) && tokens[i].End <= end {
		i++
	}
	if i < len(tokens) && tokens[i].Start < end {
		return nil, false
	}
	*cursor = i
	return tokens[lo:i], true
}

func formatStatement(d sqlsplit.Dialect, stmt string, opts Options) string {
	return formatStatementTokens(d, stmt, sqlsplit.Tokenize(d, stmt), stmt, opts)
}

func formatStatementTokens(d sqlsplit.Dialect, text string, stmtTokens []sqlsplit.Token, stmt string, opts Options) string {
	out, ok := renderTokens(d, text, stmtTokens, opts)
	if !ok || out == stmt {
		return stmt
	}
	outTokens := sqlsplit.Tokenize(d, out)
	if !equivalentTokens(text, stmtTokens, out, outTokens) {
		return stmt
	}
	if again, ok := renderTokens(d, out, outTokens, opts); !ok || again != out {
		return stmt
	}
	return out
}

func render(d sqlsplit.Dialect, stmt string, opts Options) (string, bool) {
	return renderTokens(d, stmt, sqlsplit.Tokenize(d, stmt), opts)
}

func renderTokens(d sqlsplit.Dialect, text string, tokens []sqlsplit.Token, opts Options) (string, bool) {
	nodes, ok := parseTokens(d, text, tokens)
	if !ok || !supported(nodes, d) {
		return "", false
	}
	r := renderer{w: newWriter(opts), o: opts}
	r.statement(nodes, 0)
	return r.w.b.String(), true
}

func checkTerminated(d sqlsplit.Dialect, text string, tokens []sqlsplit.Token) error {
	for _, t := range tokens {
		s := t.Text(text)
		switch t.Kind {
		case sqlsplit.TokenString:
			if !stringTerminated(d, text, t.Start, s) {
				return &SyntaxError{Offset: t.Start, Message: "unterminated string"}
			}
		case sqlsplit.TokenQuotedIdent:
			if !quotedIdentTerminated(d, s) {
				return &SyntaxError{Offset: t.Start, Message: "unterminated quoted identifier"}
			}
		case sqlsplit.TokenComment:
			if strings.HasPrefix(s, "/*") && !blockCommentTerminated(s, d == sqlsplit.Postgres || d == sqlsplit.DuckDB || d == sqlsplit.MSSQL) {
				return &SyntaxError{Offset: t.Start, Message: "unterminated comment"}
			}
		}
	}
	return nil
}

func stringTerminated(d sqlsplit.Dialect, text string, start int, s string) bool {
	if len(s) < 2 {
		return false
	}
	if s[0] == '$' {
		return dollarTerminated(s)
	}
	if isOracleQuote(d, text, start) {
		return oracleQuoteTerminated(s)
	}
	backslash := d == sqlsplit.MySQL || d == sqlsplit.ClickHouse || (s[0] == '\'' && isEscapeString(d, text, start))
	return quotedTerminated(s, s[0], backslash)
}

func quotedIdentTerminated(d sqlsplit.Dialect, s string) bool {
	if len(s) < 2 {
		return false
	}
	if s[0] == '[' {
		return bracketTerminated(s, d == sqlsplit.MSSQL)
	}
	return quotedTerminated(s, s[0], false)
}

func dollarTerminated(s string) bool {
	i := strings.IndexByte(s[1:], '$')
	if i < 0 {
		return false
	}
	tag := s[:i+2]
	return len(s) >= 2*len(tag) && strings.HasSuffix(s, tag)
}

func quotedTerminated(s string, q byte, backslash bool) bool {
	if len(s) < 2 || s[0] != q {
		return false
	}
	for i := 1; i < len(s); {
		c := s[i]
		switch {
		case backslash && c == '\\':
			i += 2
		case c == q:
			if i+1 < len(s) && s[i+1] == q {
				i += 2
				continue
			}
			return i+1 == len(s)
		default:
			i++
		}
	}
	return false
}

func bracketTerminated(s string, doubled bool) bool {
	if len(s) < 2 || s[0] != '[' {
		return false
	}
	for i := 1; i < len(s); {
		if s[i] == ']' {
			if doubled && i+1 < len(s) && s[i+1] == ']' {
				i += 2
				continue
			}
			return i+1 == len(s)
		}
		i++
	}
	return false
}

func blockCommentTerminated(s string, nested bool) bool {
	depth := 1
	for i := 2; i < len(s); {
		switch {
		case nested && strings.HasPrefix(s[i:], "/*"):
			depth++
			i += 2
		case strings.HasPrefix(s[i:], "*/"):
			depth--
			i += 2
			if depth == 0 {
				return i == len(s)
			}
		default:
			i++
		}
	}
	return false
}

func isOracleQuote(d sqlsplit.Dialect, text string, start int) bool {
	if d != sqlsplit.Oracle || start < 1 || start+1 >= len(text) {
		return false
	}
	prefix := text[start-1]
	if prefix != 'q' && prefix != 'Q' {
		return false
	}
	from := start - 1
	if from > 0 && (text[from-1] == 'n' || text[from-1] == 'N') {
		from--
	}
	if from > 0 && isIdentPart(text[from-1]) {
		return false
	}
	open := text[start+1]
	return !isSpace(open) && open != '\''
}

func oracleQuoteTerminated(s string) bool {
	if len(s) < 4 {
		return false
	}
	closer := s[1]
	switch closer {
	case '[':
		closer = ']'
	case '{':
		closer = '}'
	case '(':
		closer = ')'
	case '<':
		closer = '>'
	}
	return s[len(s)-2] == closer && s[len(s)-1] == '\''
}

func isEscapeString(d sqlsplit.Dialect, text string, start int) bool {
	if d != sqlsplit.Postgres && d != sqlsplit.DuckDB {
		return false
	}
	if start < 1 || (text[start-1] != 'E' && text[start-1] != 'e') {
		return false
	}
	return start < 2 || !isIdentPart(text[start-2])
}

func isIdentPart(c byte) bool {
	return c == '_' || c >= 'a' && c <= 'z' || c >= 'A' && c <= 'Z' || c >= '0' && c <= '9' || c == '$' || c >= 0x80
}

func isSpace(c byte) bool {
	return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\f' || c == '\v'
}

func equivalent(d sqlsplit.Dialect, a, b string) bool {
	return equivalentTokens(a, sqlsplit.Tokenize(d, a), b, sqlsplit.Tokenize(d, b))
}

func equivalentTokens(a string, aTokens []sqlsplit.Token, b string, bTokens []sqlsplit.Token) bool {
	ia, ib := 0, 0
	for {
		for ia < len(aTokens) && aTokens[ia].Kind == sqlsplit.TokenSpace {
			ia++
		}
		for ib < len(bTokens) && bTokens[ib].Kind == sqlsplit.TokenSpace {
			ib++
		}
		if ia == len(aTokens) || ib == len(bTokens) {
			return ia == len(aTokens) && ib == len(bTokens)
		}
		ta, tb := aTokens[ia], bTokens[ib]
		ia++
		ib++
		if ta.Kind != tb.Kind {
			return false
		}
		sa, sb := ta.Text(a), tb.Text(b)
		if ta.Kind == sqlsplit.TokenComment {
			if strings.TrimRight(sa, "\r\n") != strings.TrimRight(sb, "\r\n") {
				return false
			}
			continue
		}
		if sa != sb && !onlyKeywordCaseDiffers(ta.Kind, sa, sb) {
			return false
		}
	}
}

func onlyKeywordCaseDiffers(kind sqlsplit.TokenKind, a, b string) bool {
	return kind == sqlsplit.TokenWord && strings.EqualFold(a, b) && caseChangeable(a)
}
