package completion

import (
	"strings"
	"unicode"
)

// Match classes, best first.
const (
	matchPrefix = iota
	matchWord
	matchSubstring
	matchFuzzy
)

func lower(s string) string { return strings.ToLower(s) }

func isASCII(s string) bool {
	for i := 0; i < len(s); i++ {
		if s[i] >= 0x80 {
			return false
		}
	}
	return true
}

func lowerASCIIByte(b byte) byte {
	if b >= 'A' && b <= 'Z' {
		return b + ('a' - 'A')
	}
	return b
}

func isUpperASCII(b byte) bool { return b >= 'A' && b <= 'Z' }
func isLowerASCII(b byte) bool { return b >= 'a' && b <= 'z' }
func isDigitASCII(b byte) bool { return b >= '0' && b <= '9' }

func compareLower(a, b string) int {
	n := min(len(a), len(b))
	for i := 0; i < n; i++ {
		ca, cb := a[i], b[i]
		if ca >= 0x80 || cb >= 0x80 {
			return strings.Compare(lower(a), lower(b))
		}
		la, lb := lowerASCIIByte(ca), lowerASCIIByte(cb)
		if la != lb {
			if la < lb {
				return -1
			}
			return 1
		}
	}
	if len(a) < len(b) {
		return -1
	}
	if len(a) > len(b) {
		return 1
	}
	return 0
}

type prefixMatcher struct {
	lower string
	runes []rune
	ascii bool
}

func newPrefixMatcher(prefix string) prefixMatcher {
	if prefix == "" {
		return prefixMatcher{ascii: true}
	}
	low := lower(prefix)
	if isASCII(low) {
		return prefixMatcher{lower: low, ascii: true}
	}
	return prefixMatcher{lower: low, runes: []rune(low)}
}

func matchName(prefix, name string) (class int, ok bool) {
	return newPrefixMatcher(prefix).match(name)
}

func (m prefixMatcher) match(name string) (class int, ok bool) {
	if m.lower == "" {
		return matchPrefix, true
	}
	if m.ascii && isASCII(name) {
		return matchASCII(m.lower, name)
	}
	p := m.runes
	if p == nil {
		p = []rune(m.lower)
	}
	n := []rune(lower(name))
	if hasRunePrefix(n, p) {
		return matchPrefix, true
	}
	if !isSubsequence(p, n) {
		return 0, false
	}
	if wordMatch(p, splitWords(name)) {
		return matchWord, true
	}
	if hasRuneSubstring(n, p) {
		return matchSubstring, true
	}
	return matchFuzzy, true
}

func matchASCII(lowerP, name string) (int, bool) {
	if len(lowerP) > len(name) {
		return 0, false
	}
	if hasPrefixLowerASCII(name, lowerP) {
		return matchPrefix, true
	}
	if !isSubsequenceLowerASCII(lowerP, name) {
		return 0, false
	}
	if wordMatchASCII(lowerP, name) {
		return matchWord, true
	}
	if hasSubstringLowerASCII(name, lowerP) {
		return matchSubstring, true
	}
	return matchFuzzy, true
}

func hasPrefixLowerASCII(s, lowerPrefix string) bool {
	if len(lowerPrefix) > len(s) {
		return false
	}
	for i := 0; i < len(lowerPrefix); i++ {
		if lowerASCIIByte(s[i]) != lowerPrefix[i] {
			return false
		}
	}
	return true
}

func hasSubstringLowerASCII(s, lowerSub string) bool {
	limit := len(s) - len(lowerSub)
	first := lowerSub[0]
	for i := 0; i <= limit; i++ {
		if lowerASCIIByte(s[i]) != first {
			continue
		}
		matched := true
		for j := 1; j < len(lowerSub); j++ {
			if lowerASCIIByte(s[i+j]) != lowerSub[j] {
				matched = false
				break
			}
		}
		if matched {
			return true
		}
	}
	return false
}

func isSubsequenceLowerASCII(lowerP, s string) bool {
	i := 0
	for j := 0; j < len(s); j++ {
		if lowerASCIIByte(s[j]) == lowerP[i] {
			i++
			if i == len(lowerP) {
				return true
			}
		}
	}
	return false
}

func wordMatchASCII(lowerP, name string) bool {
	pLen := len(lowerP)
	var stack [128]bool
	var cur, next []bool
	if pLen <= 64 {
		cur = stack[:pLen]
		next = stack[64 : 64+pLen]
	} else {
		buf := make([]bool, pLen*2)
		cur = buf[:pLen]
		next = buf[pLen:]
	}
	step := func(word string) bool {
		clear(next)
		for i := 0; i < pLen; i++ {
			if i > 0 && !cur[i] {
				continue
			}
			maxK := min(len(word), pLen-i)
			for k := 0; k < maxK; k++ {
				if lowerASCIIByte(word[k]) != lowerP[i+k] {
					break
				}
				if i+k+1 == pLen {
					return true
				}
				next[i+k+1] = true
			}
		}
		cur, next = next, cur
		return false
	}

	wordStart := -1
	for i := 0; i < len(name); i++ {
		b := name[i]
		if b == '_' || b == '-' || b == ' ' || b == '.' || b == '$' {
			if wordStart >= 0 {
				if step(name[wordStart:i]) {
					return true
				}
				wordStart = -1
			}
			continue
		}
		if wordStart >= 0 {
			prev := name[i-1]
			if (isUpperASCII(b) && (isLowerASCII(prev) || isDigitASCII(prev))) ||
				(isDigitASCII(b) && !isDigitASCII(prev)) {
				if step(name[wordStart:i]) {
					return true
				}
				wordStart = i
			}
		} else {
			wordStart = i
		}
	}
	if wordStart >= 0 {
		return step(name[wordStart:])
	}
	return false
}

func hasRunePrefix(s, prefix []rune) bool {
	if len(prefix) > len(s) {
		return false
	}
	for i := range prefix {
		if s[i] != prefix[i] {
			return false
		}
	}
	return true
}

func hasRuneSubstring(s, sub []rune) bool {
	for i := 0; i+len(sub) <= len(s); i++ {
		if hasRunePrefix(s[i:], sub) {
			return true
		}
	}
	return false
}

func isSubsequence(p, s []rune) bool {
	i := 0
	for _, r := range s {
		if i < len(p) && r == p[i] {
			i++
		}
	}
	return i == len(p)
}

func splitWords(name string) [][]rune {
	var words [][]rune
	var cur []rune
	flush := func() {
		if len(cur) > 0 {
			words = append(words, cur)
			cur = nil
		}
	}
	rs := []rune(name)
	for i, r := range rs {
		switch {
		case r == '_' || r == '-' || r == ' ' || r == '.' || r == '$':
			flush()
			continue
		case unicode.IsUpper(r) && i > 0 && (unicode.IsLower(rs[i-1]) || unicode.IsDigit(rs[i-1])):
			flush()
		case unicode.IsDigit(r) && i > 0 && !unicode.IsDigit(rs[i-1]):
			flush()
		}
		cur = append(cur, unicode.ToLower(r))
	}
	flush()
	return words
}

// wordMatch reports whether p is spelled by prefixes of consecutive words,
// starting at any word, with each used word contributing at least one rune.
func wordMatch(p []rune, words [][]rune) bool {
	pLen := len(p)
	if pLen == 0 {
		return true
	}
	var stack [128]bool
	var cur, next []bool
	if pLen <= 64 {
		cur = stack[:pLen]
		next = stack[64 : 64+pLen]
	} else {
		buf := make([]bool, pLen*2)
		cur = buf[:pLen]
		next = buf[pLen:]
	}
	for _, w := range words {
		clear(next)
		for i := 0; i < pLen; i++ {
			if i > 0 && !cur[i] {
				continue
			}
			maxK := min(len(w), pLen-i)
			for k := 0; k < maxK; k++ {
				if w[k] != p[i+k] {
					break
				}
				if i+k+1 == pLen {
					return true
				}
				next[i+k+1] = true
			}
		}
		cur, next = next, cur
	}
	return false
}
