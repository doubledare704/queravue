package notify

import (
	"context"
	"fmt"
	"os/exec"
)

// osascriptArgs passes title and body as argv items so that no text is parsed
// as AppleScript.
func osascriptArgs(title, body string) []string {
	return []string{
		"-e", "on run argv",
		"-e", "display notification (item 1 of argv) with title (item 2 of argv)",
		"-e", "end run",
		body, title,
	}
}

func runQuiet(ctx context.Context, env []string, name string, args ...string) error {
	cmd := exec.CommandContext(ctx, name, args...) //nolint:gosec // fixed binaries; text goes in argv or env, never in a shell string
	cmd.Env = env
	if out, err := cmd.CombinedOutput(); err != nil {
		if len(out) > 200 {
			out = out[:200]
		}
		return fmt.Errorf("desktop notification: %w: %s", err, out)
	}
	return nil
}
