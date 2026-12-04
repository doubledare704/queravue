package sqlsplit

import "strings"

// TokenKind classifies a Token.
type TokenKind int

// Token kinds.
const (
	TokenSpace TokenKind = iota + 1
	TokenComment
	TokenWord
	TokenQuotedIdent
	TokenString
	TokenNumber
	TokenPunct
)

// Token is a lexical element located by byte offsets into the tokenized text.
type Token struct {
	Kind  TokenKind
	Start int
	End   int
}

// Text returns the token text.
func (t Token) Text(s string) string { return s[t.Start:t.End] }

// Tokenize splits text into tokens that cover it completely: concatenating
// their texts gives text back. Unterminated strings, identifiers and comments
// run to the end of the text. It does not parse SQL.
func Tokenize(d Dialect, text string) []Token {
	s := scanner{d: d, text: text, delim: ";"}
	out := make([]Token, 0, len(text)/4+1)
	for s.pos < len(text) {
		from := s.pos
		kind := s.next()
		out = append(out, Token{Kind: kind, Start: from, End: s.pos})
	}
	return out
}

func (s *scanner) next() TokenKind {
	text := s.text
	c := text[s.pos]
	n := len(text)
	switch {
	case isSpace(c):
		for s.pos < n && isSpace(text[s.pos]) {
			s.pos++
		}
		return TokenSpace
	case c == '-' && s.pos+1 < n && text[s.pos+1] == '-' && (s.d != MySQL || mysqlDashComment(text, s.pos)):
		s.skipLine()
		return TokenComment
	case c == '#' && s.d.hashComments():
		s.skipLine()
		return TokenComment
	case c == '/' && s.pos+1 < n && text[s.pos+1] == '*':
		s.skipBlockComment()
		return TokenComment
	case c == '\'':
		from := s.pos
		if s.skipOracleQuote() {
			return TokenString
		}
		escapes := s.d.backslashEscapes() || (s.d.dollarQuotes() && from > 0 && (text[from-1] == 'E' || text[from-1] == 'e') &&
			(from < 2 || !isIdentPart(text[from-2])))
		s.skipQuoted('\'', escapes)
		return TokenString
	case c == '"' && s.d == MySQL:
		s.skipQuoted(c, true)
		return TokenString
	case c == '"' || s.d.backtickIdents() && c == '`':
		s.skipQuoted(c, false)
		return TokenQuotedIdent
	case (s.d == SQLite || s.d == MSSQL) && c == '[':
		s.skipBracket()
		return TokenQuotedIdent
	case s.d.dollarQuotes() && c == '$' && (s.pos == 0 || !isIdentPart(text[s.pos-1])):
		if tag, ok := s.dollarTag(); ok {
			s.skipDollar(tag)
			return TokenString
		}
		s.pos++
		return TokenPunct
	case c >= '0' && c <= '9':
		for s.pos < n && (isIdentPart(text[s.pos]) || text[s.pos] == '.' && s.pos+1 < n && text[s.pos+1] >= '0' && text[s.pos+1] <= '9') {
			s.pos++
		}
		return TokenNumber
	case isIdentStart(c):
		for s.pos < n && isIdentPart(text[s.pos]) {
			s.pos++
		}
		return TokenWord
	}
	s.pos++
	return TokenPunct
}

// UnquoteIdent strips surrounding quotes and escape sequences from an identifier token, preserving partial unterminated input.
func UnquoteIdent(d Dialect, tok string) string {
	if tok == "" {
		return tok
	}
	open := tok[0]
	var closer byte
	switch open {
	case '"', '`':
		closer = open
	case '[':
		closer = ']'
	default:
		return tok
	}
	body := tok[1:]
	if open == '[' && d != MSSQL {
		if n := len(body); n > 0 && body[n-1] == ']' {
			body = body[:n-1]
		}
		return body
	}
	if n := len(body); n > 0 && body[n-1] == closer && !endsWithEscapedCloser(body, closer) {
		body = body[:n-1]
	}
	body = strings.ReplaceAll(body, string([]byte{closer, closer}), string(closer))
	if d == ClickHouse {
		body = strings.ReplaceAll(body, `\\`, `\`)
	}
	return body
}

func endsWithEscapedCloser(body string, closer byte) bool {
	n := 0
	for i := len(body) - 1; i >= 0 && body[i] == closer; i-- {
		n++
	}
	return n%2 == 0
}
