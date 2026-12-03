package service

import (
	"errors"
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestRecordRoundTripAndBinaryMissing(t *testing.T) {
	dir := t.TempDir()
	bin := filepath.Join(dir, "queravued")
	if err := os.WriteFile(bin, nil, 0o755); err != nil {
		t.Fatal(err)
	}
	data, err := Record{Label: "x", Mode: "service", Binary: bin, InstalledAt: time.Unix(1, 0).UTC()}.Encode()
	if err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(RecordPath(dir), data, 0o600); err != nil {
		t.Fatal(err)
	}
	r, err := ReadRecord(dir)
	if err != nil || r.Binary != bin || r.BinaryMissing() {
		t.Fatalf("ReadRecord = %+v, %v", r, err)
	}
	if err := os.Remove(bin); err != nil {
		t.Fatal(err)
	}
	if !r.BinaryMissing() {
		t.Fatal("deleted binary not reported missing")
	}
	if _, err := ReadRecord(t.TempDir()); !errors.Is(err, os.ErrNotExist) {
		t.Fatalf("missing record err = %v", err)
	}
}
