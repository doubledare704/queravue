package crashreport

import (
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

const (
	seededPassword = "hunter2-s3cr3t"
	seededRowValue = "alice@example.com-row-value"
)

func forcePanic(t *testing.T, dir string, value any) {
	t.Helper()
	Install(dir)
	func() {
		defer func() { Record("test source", recover()) }()
		panic(value)
	}()
}

func readOnlyReport(t *testing.T, dir string) string {
	t.Helper()
	files, err := filepath.Glob(filepath.Join(dir, FilePrefix+"*"+FileSuffix))
	if err != nil || len(files) != 1 {
		t.Fatalf("want one report, got %v (err %v)", files, err)
	}
	data, err := os.ReadFile(files[0])
	if err != nil {
		t.Fatal(err)
	}
	return string(data)
}

func TestForcedPanicWritesReport(t *testing.T) {
	dir := t.TempDir()
	var nilMap map[string]int
	Install(dir)
	func() {
		defer func() { Record("test source", recover()) }()
		nilMap["x"] = 1
	}()
	report := readOnlyReport(t, dir)
	for _, want := range []string{"core:", "os:", "source: test source", "stack:", "crashreport.TestForcedPanicWritesReport", "crashreport_test.go:", "assignment to entry in nil map"} {
		if !strings.Contains(report, want) {
			t.Errorf("report misses %q:\n%s", want, report)
		}
	}
}

func TestReportNeverContainsSeededSecrets(t *testing.T) {
	dir := t.TempDir()
	forcePanic(t, dir, errors.New("query failed: password="+seededPassword+" row "+seededRowValue))
	report := readOnlyReport(t, dir)
	for _, secret := range []string{seededPassword, seededRowValue} {
		if strings.Contains(report, secret) {
			t.Errorf("report leaks %q:\n%s", secret, report)
		}
	}
}
