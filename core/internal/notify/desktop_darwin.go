package notify

import "context"

type osShower struct{}

func platformShower() shower { return osShower{} }

// The sender shows as "Script Editor" until a signed helper exists (docs/agent.md).
func (osShower) show(ctx context.Context, title, body string) error {
	return runQuiet(ctx, nil, "/usr/bin/osascript", osascriptArgs(title, body)...)
}
