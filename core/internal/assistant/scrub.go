package assistant

import (
	"regexp"
	"strings"

	"github.com/doubledare704/queravue/core/internal/connections"
	redactpkg "github.com/doubledare704/queravue/core/internal/redact"
)

const redacted = "[redacted]"

var (
	hostPort       = regexp.MustCompile(`\b(?:\d{1,3}\.){3}\d{1,3}(?::\d+)?\b|\[[0-9a-fA-F:]+\](?::\d+)?`)
	sensitiveParam = []string{"host", "user", "pass", "addr", "server", "uri", "url", "dsn", "socket", "secret", "token"}
)

// Scrubber removes connection details from text bound for a provider.
type Scrubber struct{ literals []string }

// ScrubberFor collects the hosts, users and secrets of a saved connection.
func ScrubberFor(c connections.Connection) Scrubber {
	var s Scrubber
	for k, v := range c.Params {
		lk := strings.ToLower(k)
		for _, p := range sensitiveParam {
			if strings.Contains(lk, p) {
				s.literals = append(s.literals, v)
				break
			}
		}
	}
	for t := c.SSH; t != nil; t = t.Jump {
		s.literals = append(s.literals, t.Host, t.User)
	}
	return s
}

func (s Scrubber) literal(text string) string {
	for _, l := range s.literals {
		if len(l) >= 2 {
			text = strings.ReplaceAll(text, l, redacted)
		}
	}
	return text
}

// Query removes connection details from user-written text such as SQL.
func (s Scrubber) Query(text string) string { return s.literal(text) }

// Message also strips URLs, secrets, paths and addresses from engine text.
func (s Scrubber) Message(text string) string {
	return redactpkg.Secrets(hostPort.ReplaceAllString(s.literal(text), redacted))
}
