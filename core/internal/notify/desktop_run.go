//go:build darwin || windows

package notify

import (
	"context"
	"fmt"
	"os/exec"
)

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
