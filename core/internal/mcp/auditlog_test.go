package mcp

import (
	"errors"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/agent"
)

func TestReadAuditNewestFirstFilteredAndPaged(t *testing.T) {
	var b strings.Builder
	for i := range 5 {
		conn := "a"
		if i%2 == 1 {
			conn = "b"
		}
		b.WriteString(`{"time":"2026-01-01T00:00:0` + strconv.Itoa(i) + `Z","client":"c","tool":"run_query","connection_id":"` + conn + `","error_kind":"NOT_READ_ONLY","rows":` + strconv.Itoa(i) + "}\n")
	}
	b.WriteString("not json\n")
	path := filepath.Join(t.TempDir(), "audit.ndjson")
	if err := os.WriteFile(path, []byte(b.String()), 0o600); err != nil {
		t.Fatal(err)
	}

	page1, err := ReadAudit(path, "a", 2, "")
	if err != nil || len(page1.Entries) != 2 || page1.Entries[0].Rows != 4 || page1.NextPageToken == "" {
		t.Fatalf("page1 = %v, %v", page1, err)
	}
	if page1.Entries[0].ErrorKind.String() != "MCP_ERROR_KIND_NOT_READ_ONLY" {
		t.Errorf("error kind = %v", page1.Entries[0].ErrorKind)
	}
	appendAudit(t, path, `{"time":"2026-01-01T00:01:00Z","tool":"run_query","connection_id":"a","rows":99}`+"\n")
	page2, err := ReadAudit(path, "a", 2, page1.NextPageToken)
	if err != nil || len(page2.Entries) != 1 || page2.Entries[0].Rows != 0 || page2.NextPageToken != "" {
		t.Fatalf("page2 after an append = %v, %v", page2, err)
	}
	if _, err := ReadAudit(path, "", 0, "x"); !errors.Is(err, ErrInvalidAuditToken) {
		t.Errorf("bad page token: %v", err)
	}
	missing, err := ReadAudit(filepath.Join(t.TempDir(), "none"), "", 0, "")
	if err != nil || len(missing.Entries) != 0 {
		t.Errorf("missing log = %v, %v", missing, err)
	}
}

func appendAudit(t *testing.T, path, line string) {
	t.Helper()
	f, err := os.OpenFile(path, os.O_APPEND|os.O_WRONLY, 0o600)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = f.Close() }()
	if _, err := f.WriteString(line); err != nil {
		t.Fatal(err)
	}
}

func TestReadAuditAcrossRotationAndStaleToken(t *testing.T) {
	path := filepath.Join(t.TempDir(), "audit.ndjson")
	w, err := agent.OpenRotatingFile(path, 400, AuditFiles)
	if err != nil {
		t.Fatal(err)
	}
	defer func() { _ = w.Close() }()
	write := func(i int) {
		line := `{"time":"2026-01-01T00:00:00Z","tool":"run_query","rows":` + strconv.Itoa(i) + "}\n"
		if _, err := w.Write([]byte(line)); err != nil {
			t.Fatal(err)
		}
	}
	for i := range 12 {
		write(i)
	}
	if _, err := os.Stat(path + ".1"); err != nil {
		t.Fatalf("log did not rotate: %v", err)
	}
	page1, err := ReadAudit(path, "", 5, "")
	if err != nil || len(page1.Entries) != 5 || page1.Entries[0].Rows != 11 || page1.Entries[4].Rows != 7 {
		t.Fatalf("page1 = %v, %v", page1, err)
	}
	page2, err := ReadAudit(path, "", 5, page1.NextPageToken)
	if err != nil || len(page2.Entries) == 0 || page2.Entries[0].Rows != 6 {
		t.Fatalf("page2 across the rotation boundary = %v, %v", page2, err)
	}
	for i := 12; i < 60; i++ {
		write(i)
	}
	if _, err := ReadAudit(path, "", 5, page1.NextPageToken); !errors.Is(err, ErrStaleAuditToken) {
		t.Errorf("token after the oldest file was dropped: %v", err)
	}
	if _, err := os.Stat(path + ".3"); err == nil {
		t.Error("retention exceeded")
	}
}
