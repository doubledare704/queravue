package notify

import "github.com/doubledare704/queravue/core/internal/redact"

var (
	errorTextByKind = map[string]string{ //nolint:gosec // user-facing error texts, not credentials
		"network":               "The database could not be reached.",
		"tunnel_lost":           "The network tunnel was lost.",
		"timeout":               "The run took longer than its timeout.",
		"secrets_locked":        "The credential store was locked.",
		"server":                "The database server reported an error.",
		"auth":                  "The database rejected the credentials.",
		"confirmation_required": "The job needs a confirmation before it can run.",
		"script_changed":        "The script changed since it was confirmed.",
		"write_not_allowed":     "The job tried to write on a connection that does not allow it.",
		"parse":                 "A file could not be parsed.",
		"mapping":               "A value could not be mapped.",
		"constraint":            "A constraint was violated.",
		"unsupported":           "The operation is not supported.",
		"unsupported_kind":      "This core cannot run this kind of job.",
		"canceled":              "The run was canceled.",
		"internal":              "An internal error occurred.",
	}
)

// ErrorText is the fixed sentence for an error kind; it carries no data.
func ErrorText(kind string) string {
	if text, ok := errorTextByKind[kind]; ok {
		return text
	}
	return "The run failed."
}

// RedactMessage cuts and redacts an engine message for a notification body.
func RedactMessage(message string) string { return redact.Message(message) }
