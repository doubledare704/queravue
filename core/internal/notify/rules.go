package notify

import (
	"errors"
	"fmt"
	"net"
	"net/http"
	"net/url"
	"strings"
)

// SlackHost is the only host a Slack channel may post to.
const SlackHost = "hooks.slack.com"

const (
	maxHeaders       = 20
	maxHeaderValue   = 1024
	maxChannelName   = 80
	maxSecretLength  = 4096
	maxURLLength     = 2048
	reservedHeaderNS = "x-queravue-"
)

var reservedHeaders = map[string]bool{
	"host": true, "content-length": true, "content-type": true, "idempotency-key": true,
	"user-agent": true, "transfer-encoding": true, "connection": true,
}

// ErrInvalidChannel marks a rejected channel definition. The message is safe to show.
var ErrInvalidChannel = errors.New("invalid channel")

func invalid(format string, args ...any) error {
	return fmt.Errorf("%w: %s", ErrInvalidChannel, fmt.Sprintf(format, args...))
}

func isLoopbackHost(host string) bool {
	if strings.EqualFold(host, "localhost") {
		return true
	}
	ip := net.ParseIP(host)
	return ip != nil && ip.IsLoopback()
}

// ValidateURL applies the scheme and host rules of ADR 0032 §4 and §5.
func ValidateURL(kind Kind, raw string) error {
	if len(raw) > maxURLLength {
		return invalid("the URL is too long")
	}
	u, err := url.Parse(raw)
	if err != nil || u.Host == "" || u.User != nil {
		return invalid("the URL is not valid")
	}
	host := u.Hostname()
	switch kind {
	case KindSlack:
		if u.Scheme != "https" || !strings.EqualFold(host, SlackHost) {
			return invalid("a Slack URL must be https://%s/...", SlackHost)
		}
	case KindWebhook:
		if u.Scheme != "https" && !(u.Scheme == "http" && isLoopbackHost(host)) {
			return invalid("a webhook URL must use https (http only for localhost)")
		}
	default:
		return invalid("this channel kind has no URL")
	}
	return nil
}

// ValidateHeaders rejects headers a webhook may not set.
func ValidateHeaders(headers map[string]string) error {
	if len(headers) > maxHeaders {
		return invalid("at most %d headers", maxHeaders)
	}
	for name, value := range headers {
		lower := strings.ToLower(name)
		switch {
		case !validHeaderName(name):
			return invalid("%q is not a valid header name", name)
		case reservedHeaders[lower] || strings.HasPrefix(lower, reservedHeaderNS):
			return invalid("the header %q is set by Queravue", name)
		case !validHeaderValue(value) || len(value) > maxHeaderValue:
			return invalid("the value of header %q is not valid", name)
		}
	}
	return nil
}

func validateName(name string) error {
	if strings.TrimSpace(name) == "" {
		return invalid("a channel needs a name")
	}
	if len(name) > maxChannelName {
		return invalid("the channel name is too long")
	}
	return nil
}

func noRedirects(*http.Request, []*http.Request) error { return http.ErrUseLastResponse }

func validHeaderName(name string) bool {
	if name == "" {
		return false
	}
	for _, r := range name {
		if r > 0x7e || r <= 0x20 || strings.ContainsRune("()<>@,;:\\\"/[]?={}", r) {
			return false
		}
	}
	return true
}

func validHeaderValue(value string) bool {
	for _, r := range value {
		if r == '\r' || r == '\n' || r == 0 || r == 0x7f {
			return false
		}
	}
	return true
}
