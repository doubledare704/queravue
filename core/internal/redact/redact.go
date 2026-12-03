// Package redact removes credentials and locations from engine messages
// before they are logged, stored or sent (ADR 0003, ADR 0032 §4).
package redact

import (
	"regexp"
	"strings"
	"unicode/utf8"
)

// MaxMessageRunes is the cut applied by Message.
const MaxMessageRunes = 300

var (
	urlPattern     = regexp.MustCompile(`[A-Za-z][A-Za-z0-9+.-]*://\S+`)
	secretPair     = regexp.MustCompile(`(?i)\b(password|passwd|pwd|secret|token|api[_-]?key|authorization|sslpassword)\b\s*[=:]\s*("[^"]*"|'[^']*'|\S+)`)
	absolutePath   = regexp.MustCompile(`(?:[A-Za-z]:\\|/)(?:[\w.@ -]+[/\\])+[\w.@ -]*`)
	whitespaceRuns = regexp.MustCompile(`\s+`)
)

// Secrets strips URLs, key=value secrets and absolute paths and collapses whitespace.
func Secrets(message string) string {
	message = urlPattern.ReplaceAllString(message, "[url]")
	message = secretPair.ReplaceAllString(message, "$1=[redacted]")
	message = absolutePath.ReplaceAllString(message, "[path]")
	return strings.TrimSpace(whitespaceRuns.ReplaceAllString(message, " "))
}

// Message is Secrets cut at MaxMessageRunes.
func Message(message string) string {
	message = Secrets(message)
	if utf8.RuneCountInString(message) > MaxMessageRunes {
		message = string([]rune(message)[:MaxMessageRunes]) + "…"
	}
	return message
}
