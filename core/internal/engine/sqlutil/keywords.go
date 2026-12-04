package sqlutil

import "strings"

// LeadingWord returns the upper-cased first keyword in sql, skipping -- and /* */ comments.
func LeadingWord(sql string) string {
	if words := leadingWords(sql, 1, false); len(words) > 0 {
		return words[0]
	}
	return ""
}

// LeadingWordHash returns the upper-cased first keyword in sql, skipping --, # and /* */ comments.
func LeadingWordHash(sql string) string {
	if words := leadingWords(sql, 1, true); len(words) > 0 {
		return words[0]
	}
	return ""
}

// LeadingWords returns up to n upper-cased keywords from sql, skipping -- and /* */ comments.
func LeadingWords(sql string, n int) []string {
	return leadingWords(sql, n, false)
}

func leadingWords(s string, n int, hashComment bool) []string {
	var out []string
	for len(out) < n {
		s = strings.TrimLeft(s, " \t\r\n(")
		switch {
		case strings.HasPrefix(s, "--"), hashComment && strings.HasPrefix(s, "#"):
			i := strings.IndexByte(s, '\n')
			if i < 0 {
				return out
			}
			s = s[i+1:]
		case strings.HasPrefix(s, "/*"):
			i := strings.Index(s, "*/")
			if i < 0 {
				return out
			}
			s = s[i+2:]
		default:
			i := 0
			for i < len(s) && (s[i] >= 'a' && s[i] <= 'z' || s[i] >= 'A' && s[i] <= 'Z') {
				i++
			}
			if i == 0 {
				return out
			}
			out = append(out, strings.ToUpper(s[:i]))
			s = s[i:]
		}
	}
	return out
}
