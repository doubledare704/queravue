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

const (
	powershellTitleEnv = "QUERAVUE_TOAST_TITLE"
	powershellBodyEnv  = "QUERAVUE_TOAST_BODY"
)

const powershellToastScript = `$ErrorActionPreference = 'Stop'
[Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
[Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType = WindowsRuntime] | Out-Null
$title = [System.Security.SecurityElement]::Escape($env:` + powershellTitleEnv + `)
$body = [System.Security.SecurityElement]::Escape($env:` + powershellBodyEnv + `)
$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
$xml.LoadXml("<toast><visual><binding template='ToastGeneric'><text>$title</text><text>$body</text></binding></visual></toast>")
$appId = '{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe'
[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier($appId).Show([Windows.UI.Notifications.ToastNotification]::new($xml))`

func powershellArgs() []string {
	return []string{"-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-Command", powershellToastScript}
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
