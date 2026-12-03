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
