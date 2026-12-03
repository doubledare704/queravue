package notify

import (
	"context"
	"os"
)

type osShower struct{}

func platformShower() shower { return osShower{} }

func (osShower) show(ctx context.Context, title, body string) error {
	env := append(os.Environ(), powershellTitleEnv+"="+title, powershellBodyEnv+"="+body)
	return runQuiet(ctx, env, "powershell.exe", powershellArgs()...)
}
