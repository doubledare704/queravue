package service

import (
	"bytes"
	"encoding/xml"
	"fmt"
	"strings"
	"text/template"
)

var templateFuncs = template.FuncMap{
	"xml":     xmlEscape,
	"systemd": systemdQuote,
	"winarg":  windowsArg,
}

func windowsArg(s string) string {
	if s != "" && !strings.ContainsAny(s, " \t\"") {
		return s
	}
	var b strings.Builder
	b.WriteByte('"')
	backslashes := 0
	for _, r := range s {
		switch r {
		case '\\':
			backslashes++
			continue
		case '"':
			b.WriteString(strings.Repeat(`\`, 2*backslashes+1))
		default:
			b.WriteString(strings.Repeat(`\`, backslashes))
		}
		backslashes = 0
		b.WriteRune(r)
	}
	b.WriteString(strings.Repeat(`\`, 2*backslashes))
	b.WriteByte('"')
	return b.String()
}

func xmlEscape(s string) string {
	var b strings.Builder
	_ = xml.EscapeText(&b, []byte(s))
	return b.String()
}

func systemdQuote(s string) string {
	r := strings.NewReplacer(`\`, `\\`, `"`, `\"`, "%", "%%", "$", "$$")
	return `"` + r.Replace(s) + `"`
}

func validateSpec(spec Spec) error {
	if containsControl(spec.Binary) {
		return fmt.Errorf("service: binary path contains forbidden control character")
	}
	for i, arg := range spec.Args {
		if containsControl(arg) {
			return fmt.Errorf("service: arg %d contains forbidden control character", i)
		}
	}
	return nil
}

func containsControl(s string) bool {
	return strings.ContainsAny(s, "\r\n\x00")
}

func render(name, text string, spec Spec) ([]byte, error) {
	if err := validateSpec(spec); err != nil {
		return nil, err
	}
	t, err := template.New(name).Funcs(templateFuncs).Parse(text)
	if err != nil {
		return nil, fmt.Errorf("service: parse %s template: %w", name, err)
	}
	var buf bytes.Buffer
	if err := t.Execute(&buf, spec); err != nil {
		return nil, fmt.Errorf("service: render %s: %w", name, err)
	}
	return buf.Bytes(), nil
}

// RenderPlist returns the launchd job definition. ProcessType is left at its
// default on purpose: Background was 2x to 16x slower in spike S1.
func RenderPlist(spec Spec) ([]byte, error) { return render("plist", plistTemplate, spec) }

// RenderUnit returns the systemd user unit.
func RenderUnit(spec Spec) ([]byte, error) { return render("unit", unitTemplate, spec) }

// RenderTaskXML returns the Task Scheduler definition as UTF-8 text.
func RenderTaskXML(spec Spec) ([]byte, error) { return render("task", taskTemplate, spec) }

const plistTemplate = `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>{{xml .Label}}</string>
	<key>ProgramArguments</key>
	<array>
		<string>{{xml .Binary}}</string>
{{- range .Args}}
		<string>{{xml .}}</string>
{{- end}}
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<dict>
		<key>SuccessfulExit</key>
		<false/>
	</dict>
	<key>ThrottleInterval</key>
	<integer>30</integer>
{{- if .StderrPath}}
	<key>StandardErrorPath</key>
	<string>{{xml .StderrPath}}</string>
{{- end}}
</dict>
</plist>
`

const unitTemplate = `[Unit]
Description=Queravue background agent

[Service]
ExecStart={{systemd .Binary}}{{range .Args}} {{systemd .}}{{end}}
# mixed: an AppImage's FUSE process must outlive the agent while it drains.
KillMode=mixed
Restart=on-failure
RestartSec=5

[Install]
WantedBy=default.target
`

const taskTemplate = `<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.4" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo>
    <Description>Queravue background agent</Description>
  </RegistrationInfo>
  <Triggers>
    <LogonTrigger>
      <Enabled>true</Enabled>
      <UserId>{{xml .User}}</UserId>
    </LogonTrigger>
  </Triggers>
  <Principals>
    <Principal id="Author">
      <UserId>{{xml .User}}</UserId>
      <LogonType>InteractiveToken</LogonType>
      <RunLevel>LeastPrivilege</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <StartWhenAvailable>true</StartWhenAvailable>
    <AllowHardTerminate>true</AllowHardTerminate>
    <Hidden>true</Hidden>
    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>
    <RestartOnFailure>
      <Interval>PT1M</Interval>
      <Count>999</Count>
    </RestartOnFailure>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>{{xml .Binary}}</Command>
      <Arguments>{{range $i, $a := .Args}}{{if $i}} {{end}}{{xml (winarg $a)}}{{end}}</Arguments>
    </Exec>
  </Actions>
</Task>
`
