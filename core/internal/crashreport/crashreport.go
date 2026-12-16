// Package crashreport writes local-only crash reports for recovered panics (ADR 0045).
package crashreport

import (
	"fmt"
	"log/slog"
	"os"
	"path/filepath"
	"runtime"
	"runtime/debug"
	"strings"
	"sync/atomic"
	"time"

	"github.com/doubledare704/queravue/core/internal/atomicfile"
	"github.com/doubledare704/queravue/core/internal/redact"
	"github.com/doubledare704/queravue/core/internal/version"
)

// FilePrefix and FileSuffix name report files so the app can find them next to the logs.
const (
	FilePrefix = "crash-"
	FileSuffix = ".txt"
)

var installedDir atomic.Pointer[string]

// Install makes Record write into dir; before it, Record does nothing.
func Install(dir string) { installedDir.Store(&dir) }

// Record writes a report for a panic recovered by the caller, from inside its deferred function.
func Record(source string, recovered any) {
	dir := installedDir.Load()
	if dir == nil {
		return
	}
	if _, err := Write(*dir, source, recovered, debug.Stack(), time.Now()); err != nil {
		slog.Error("crashreport: write failed", "err", err)
	}
}

// Write stores a report in dir and returns its path.
func Write(dir, source string, recovered any, stack []byte, now time.Time) (string, error) {
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return "", fmt.Errorf("crashreport: create dir: %w", err)
	}
	path := filepath.Join(dir, fmt.Sprintf("%score-%s%s", FilePrefix, now.UTC().Format("20060102T150405.000Z"), FileSuffix))
	if err := atomicfile.Write(path, []byte(render(source, recovered, stack, now)), 0o600); err != nil {
		return "", err
	}
	return path, nil
}

// Only runtime errors carry their message: other panic values may embed SQL or row data.
func describe(recovered any) string {
	if err, ok := recovered.(runtime.Error); ok {
		return redact.Message(err.Error())
	}
	return fmt.Sprintf("%T", recovered)
}

func render(source string, recovered any, stack []byte, now time.Time) string {
	var b strings.Builder
	fmt.Fprintf(&b, "Queravue core crash report\ntime: %s\ncore: %s\nos: %s/%s\ngo: %s\nsource: %s\npanic: %s\n\nstack:\n",
		now.UTC().Format(time.RFC3339), version.Version, runtime.GOOS, runtime.GOARCH, runtime.Version(), redact.Message(source), describe(recovered))
	for line := range strings.SplitSeq(strings.TrimSpace(string(stack)), "\n") {
		b.WriteString(stackLine(line))
		b.WriteByte('\n')
	}
	return b.String()
}

// Keeps function names and file:line only: no arguments, no absolute paths.
func stackLine(line string) string {
	if strings.HasPrefix(line, "\t") {
		location, _, _ := strings.Cut(strings.TrimSpace(line), " ")
		return "\t" + location[strings.LastIndexByte(location, '/')+1:]
	}
	if open := strings.LastIndexByte(line, '('); open > 0 && strings.HasSuffix(line, ")") {
		return line[:open]
	}
	return line
}
