package mcp

import (
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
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
	page2, err := ReadAudit(path, "a", 2, page1.NextPageToken)
	if err != nil || len(page2.Entries) != 1 || page2.Entries[0].Rows != 0 || page2.NextPageToken != "" {
		t.Fatalf("page2 = %v, %v", page2, err)
	}
	if _, err := ReadAudit(path, "", 0, "x"); err == nil {
		t.Error("bad page token accepted")
	}
	missing, err := ReadAudit(filepath.Join(t.TempDir(), "none"), "", 0, "")
	if err != nil || len(missing.Entries) != 0 {
		t.Errorf("missing log = %v, %v", missing, err)
	}
}
