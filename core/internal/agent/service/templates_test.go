package service

import (
	"flag"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

var update = flag.Bool("update", false, "rewrite golden files")

func goldenSpec() Spec {
	return Spec{
		Label:      "com.queravue.agent",
		Binary:     `/Applications/Queravue & Co.app/Contents/MacOS/queravued`,
		Args:       []string{"agent", "run", "--state-dir", "/Users/a b/State", "--log-level", "info"},
		User:       `DESKTOP\ada`,
		StderrPath: "/Users/a b/State/logs/agent.stderr.log",
	}
}

func TestRenderGoldens(t *testing.T) {
	tests := []struct {
		golden string
		render func(Spec) ([]byte, error)
	}{
		{"agent.plist", RenderPlist},
		{"agent.service", RenderUnit},
		{"agent.task.xml", RenderTaskXML},
	}
	for _, tt := range tests {
		t.Run(tt.golden, func(t *testing.T) {
			got, err := tt.render(goldenSpec())
			if err != nil {
				t.Fatal(err)
			}
			path := filepath.Join("testdata", tt.golden)
			if *update {
				if err := os.WriteFile(path, got, 0o644); err != nil {
					t.Fatal(err)
				}
			}
			want, err := os.ReadFile(path)
			if err != nil {
				t.Fatal(err)
			}
			if string(got) != string(want) {
				t.Fatalf("%s differs from golden (run with -update):\n%s", tt.golden, got)
			}
		})
	}
}

func TestPlistDoesNotSetProcessType(t *testing.T) {
	got, err := RenderPlist(goldenSpec())
	if err != nil {
		t.Fatal(err)
	}
	if strings.Contains(string(got), "ProcessType") {
		t.Fatal("ProcessType must stay at its default (spike S1)")
	}
}

func TestUnitQuotesSpecialCharacters(t *testing.T) {
	got, err := RenderUnit(Spec{Binary: "/opt/50%/q", Args: []string{`a"b`, "$HOME"}})
	if err != nil {
		t.Fatal(err)
	}
	want := `ExecStart="/opt/50%%/q" "a\"b" "$$HOME"`
	if !strings.Contains(string(got), want) {
		t.Fatalf("unit = %s, want line %s", got, want)
	}
}

func TestValidateLabel(t *testing.T) {
	for label, ok := range map[string]bool{
		"com.queravue.agent": true, "queravue-agent": true, "QueravueAgent": true,
		"": false, "../x": false, "a b": false, "-x": false, "a/b": false,
	} {
		if got := ValidateLabel(label) == nil; got != ok {
			t.Errorf("ValidateLabel(%q) ok = %v, want %v", label, got, ok)
		}
	}
}

func TestWindowsArg(t *testing.T) {
	tests := map[string]string{
		`plain`:                 `plain`,
		`a b`:                   `"a b"`,
		`C:\Users\Ada L\State\`: `"C:\Users\Ada L\State\\"`,
		`say "hi"`:              `"say \"hi\""`,
		`back\"slash`:           `"back\\\"slash"`,
		``:                      `""`,
	}
	for in, want := range tests {
		if got := windowsArg(in); got != want {
			t.Errorf("windowsArg(%q) = %s, want %s", in, got, want)
		}
	}
}
