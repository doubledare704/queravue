package service

import (
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"time"
)

// RecordFileName is the install record in the state dir. agent.json is removed
// whenever the agent exits, so the registered binary needs a file that stays.
const RecordFileName = "agent-service.json"

// Record is what the installer registered.
type Record struct {
	Label       string    `json:"label"`
	Mode        string    `json:"mode"`
	Binary      string    `json:"binary"`
	Args        []string  `json:"args"`
	InstalledAt time.Time `json:"installedAt"`
}

// RecordPath is where the record of state lives.
func RecordPath(stateDir string) string { return filepath.Join(stateDir, RecordFileName) }

// ReadRecord returns the record, or os.ErrNotExist.
func ReadRecord(stateDir string) (Record, error) {
	var r Record
	data, err := os.ReadFile(RecordPath(stateDir))
	if err != nil {
		return r, fmt.Errorf("service: read %s: %w", RecordFileName, err)
	}
	if err := json.Unmarshal(data, &r); err != nil {
		return r, fmt.Errorf("service: decode %s: %w", RecordFileName, err)
	}
	return r, nil
}

// Encode returns the record as it is written to disk.
func (r Record) Encode() ([]byte, error) {
	data, err := json.MarshalIndent(r, "", "  ")
	if err != nil {
		return nil, fmt.Errorf("service: encode record: %w", err)
	}
	return append(data, '\n'), nil
}

// BinaryMissing reports whether the registered binary is gone from disk.
func (r Record) BinaryMissing() bool {
	_, err := os.Stat(r.Binary)
	return errors.Is(err, os.ErrNotExist)
}
