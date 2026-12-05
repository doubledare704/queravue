package querybuilder

import (
	"strings"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

type token struct {
	kind  sqlsplit.TokenKind
	start int
	end   int
	text  string
	up    string
}

func (t token) isWord(w string) bool { return t.kind == sqlsplit.TokenWord && t.up == w }

func (t token) isPunct(p string) bool { return t.kind == sqlsplit.TokenPunct && t.text == p }

func (t token) isIdent() bool {
	return t.kind == sqlsplit.TokenWord || t.kind == sqlsplit.TokenQuotedIdent
}

func lexTokens(lexer sqlsplit.Dialect, sql string) ([]token, bool, *queravuev1.QueryBuilderError) {
	raw := sqlsplit.Tokenize(lexer, sql)
	out := make([]token, 0, len(raw))
	commentsDropped := false

	for _, r := range raw {
		text := r.Text(sql)
		switch r.Kind {
		case sqlsplit.TokenSpace:
			continue
		case sqlsplit.TokenComment:
			commentsDropped = true
			if strings.HasPrefix(text, "/*") && !isBlockCommentClosed(lexer, text) {
				return nil, commentsDropped, parseError("unterminated block comment", r.Start)
			}
			continue
		case sqlsplit.TokenQuotedIdent:
			if !isQuotedIdentClosed(lexer, text) {
				return nil, commentsDropped, parseError("unterminated quoted identifier", r.Start)
			}
		case sqlsplit.TokenString:
			hasPrefix := len(out) > 0 && out[len(out)-1].kind == sqlsplit.TokenWord && out[len(out)-1].end == r.Start
			var prefixUp string
			if hasPrefix {
				prefixUp = out[len(out)-1].up
			}
			if !isStringClosed(lexer, text, prefixUp) {
				return nil, commentsDropped, parseError("unterminated string literal", r.Start)
			}
			if merged, ok := tryMergePrefixedString(lexer, out, r, text); ok {
				out[len(out)-1] = merged
				continue
			}
		}
		tok := token{kind: r.Kind, start: r.Start, end: r.End, text: text}
		if r.Kind == sqlsplit.TokenWord {
			tok.up = strings.ToUpper(text)
		}
		out = append(out, tok)
	}

	out = mergeScientificNumbers(out)
	return out, commentsDropped, nil
}

func tryMergePrefixedString(lexer sqlsplit.Dialect, out []token, r sqlsplit.Token, text string) (token, bool) {
	if len(out) == 0 {
		return token{}, false
	}
	prev := out[len(out)-1]
	if prev.kind != sqlsplit.TokenWord || prev.end != r.Start {
		return token{}, false
	}
	switch {
	case lexer == sqlsplit.MSSQL && prev.up == "N":
	case (lexer == sqlsplit.Postgres || lexer == sqlsplit.DuckDB) && prev.up == "E":
	case lexer == sqlsplit.Oracle && (prev.up == "Q" || prev.up == "NQ"):
	default:
		return token{}, false
	}
	return token{kind: sqlsplit.TokenString, start: prev.start, end: r.End, text: prev.text + text}, true
}

func mergeScientificNumbers(toks []token) []token {
	out := make([]token, 0, len(toks))
	for i := 0; i < len(toks); i++ {
		if i+2 < len(toks) && toks[i].kind == sqlsplit.TokenNumber &&
			(strings.HasSuffix(toks[i].text, "e") || strings.HasSuffix(toks[i].text, "E")) &&
			(toks[i+1].isPunct("+") || toks[i+1].isPunct("-")) &&
			toks[i+2].kind == sqlsplit.TokenNumber &&
			toks[i].end == toks[i+1].start && toks[i+1].end == toks[i+2].start {
			out = append(out, token{
				kind:  sqlsplit.TokenNumber,
				start: toks[i].start,
				end:   toks[i+2].end,
				text:  toks[i].text + toks[i+1].text + toks[i+2].text,
			})
			i += 2
			continue
		}
		out = append(out, toks[i])
	}
	return out
}

func isBlockCommentClosed(lexer sqlsplit.Dialect, text string) bool {
	if strings.HasPrefix(text, "--") || strings.HasPrefix(text, "#") {
		return true
	}
	if !strings.HasPrefix(text, "/*") {
		return true
	}
	nested := lexer == sqlsplit.Postgres || lexer == sqlsplit.DuckDB || lexer == sqlsplit.MSSQL
	depth := 1
	i := 2
	for i < len(text) {
		switch {
		case nested && strings.HasPrefix(text[i:], "/*"):
			depth++
			i += 2
		case strings.HasPrefix(text[i:], "*/"):
			depth--
			i += 2
			if depth == 0 {
				return i == len(text)
			}
		default:
			i++
		}
	}
	return false
}

func isQuotedIdentClosed(lexer sqlsplit.Dialect, text string) bool {
	if len(text) < 2 {
		return false
	}
	open := text[0]
	if open == '[' {
		for i := 1; i < len(text); i++ {
			if text[i] == ']' {
				if lexer == sqlsplit.MSSQL && i+1 < len(text) && text[i+1] == ']' {
					i++
					continue
				}
				return i == len(text)-1
			}
		}
		return false
	}
	for i := 1; i < len(text); i++ {
		if text[i] == open {
			if i+1 < len(text) && text[i+1] == open {
				i++
				continue
			}
			return i == len(text)-1
		}
	}
	return false
}

func isStringClosed(lexer sqlsplit.Dialect, text, prefixUp string) bool {
	if len(text) < 2 {
		return false
	}
	if (lexer == sqlsplit.Postgres || lexer == sqlsplit.DuckDB) && text[0] == '$' {
		second := strings.IndexByte(text[1:], '$')
		if second < 0 {
			return false
		}
		tag := text[:second+2]
		return len(text) >= 2*len(tag) && strings.HasSuffix(text, tag)
	}
	if lexer == sqlsplit.Oracle && (prefixUp == "Q" || prefixUp == "NQ") && text[0] == '\'' {
		if len(text) < 4 {
			return false
		}
		open := text[1]
		closer := oracleQuoteCloser(open)
		return text[len(text)-2] == closer && text[len(text)-1] == '\''
	}
	q := text[0]
	backslash := lexer == sqlsplit.MySQL || lexer == sqlsplit.ClickHouse ||
		((lexer == sqlsplit.Postgres || lexer == sqlsplit.DuckDB) && prefixUp == "E")
	for i := 1; i < len(text); i++ {
		c := text[i]
		if backslash && c == '\\' {
			i++
			continue
		}
		if c == q {
			if i+1 < len(text) && text[i+1] == q {
				i++
				continue
			}
			return i == len(text)-1
		}
	}
	return false
}

func oracleQuoteCloser(open byte) byte {
	switch open {
	case '[':
		return ']'
	case '{':
		return '}'
	case '(':
		return ')'
	case '<':
		return '>'
	default:
		return open
	}
}

func (p *parser) unquote(tok token) string {
	if tok.kind != sqlsplit.TokenQuotedIdent {
		return tok.text
	}
	return sqlsplit.UnquoteIdent(p.lexer, tok.text)
}

func (p *parser) unquoteString(raw string) string {
	if (p.lexer == sqlsplit.Postgres || p.lexer == sqlsplit.DuckDB) && strings.HasPrefix(raw, "$") {
		second := strings.IndexByte(raw[1:], '$')
		tag := raw[:second+2]
		return raw[len(tag) : len(raw)-len(tag)]
	}
	if p.lexer == sqlsplit.Oracle && len(raw) >= 4 && (raw[0] == 'q' || raw[0] == 'Q' || raw[0] == 'n' || raw[0] == 'N') {
		qIdx := strings.IndexByte(raw, '\'')
		if qIdx > 0 && qIdx+2 < len(raw) {
			return raw[qIdx+2 : len(raw)-2]
		}
	}
	if p.lexer == sqlsplit.MSSQL && (strings.HasPrefix(raw, "N'") || strings.HasPrefix(raw, "n'")) {
		return strings.ReplaceAll(raw[2:len(raw)-1], "''", "'")
	}
	backslash := p.lexer == sqlsplit.MySQL || p.lexer == sqlsplit.ClickHouse
	if (p.lexer == sqlsplit.Postgres || p.lexer == sqlsplit.DuckDB) && (strings.HasPrefix(raw, "E'") || strings.HasPrefix(raw, "e'")) {
		backslash = true
		raw = raw[1:]
	}
	quote := raw[0]
	body := raw[1 : len(raw)-1]
	if !backslash {
		return strings.ReplaceAll(body, string([]byte{quote, quote}), string(quote))
	}
	return unescapeBackslashString(body, quote)
}

func unescapeBackslashString(body string, quote byte) string {
	var b strings.Builder
	b.Grow(len(body))
	for i := 0; i < len(body); i++ {
		c := body[i]
		if c == quote && i+1 < len(body) && body[i+1] == quote {
			b.WriteByte(quote)
			i++
			continue
		}
		if c == '\\' && i+1 < len(body) {
			i++
			switch body[i] {
			case '0':
				b.WriteByte(0)
			case 'b':
				b.WriteByte('\b')
			case 'n':
				b.WriteByte('\n')
			case 'r':
				b.WriteByte('\r')
			case 't':
				b.WriteByte('\t')
			case 'Z':
				b.WriteByte(0x1a)
			case '\\', '\'', '"':
				b.WriteByte(body[i])
			default:
				b.WriteByte(body[i])
			}
			continue
		}
		b.WriteByte(c)
	}
	return b.String()
}

func parseError(msg string, offset int) *queravuev1.QueryBuilderError {
	off := uint32(max(offset, 0)) //nolint:gosec // bounded by input string length
	return &queravuev1.QueryBuilderError{
		Kind:    queravuev1.QueryBuilderErrorKind_QUERY_BUILDER_ERROR_KIND_PARSE,
		Message: msg,
		Offset:  &off,
	}
}

func unsupportedError(msg string, offset int) *queravuev1.QueryBuilderError {
	off := uint32(max(offset, 0)) //nolint:gosec // bounded by input string length
	return &queravuev1.QueryBuilderError{
		Kind:    queravuev1.QueryBuilderErrorKind_QUERY_BUILDER_ERROR_KIND_UNSUPPORTED_CONSTRUCT,
		Message: msg,
		Offset:  &off,
	}
}
