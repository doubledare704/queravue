//go:build !darwin && !linux && !windows

package service

// DefaultLabel is unused on this OS.
const DefaultLabel = "queravue-agent"

// New always fails: there is no service manager to drive.
func New(string, Effects) (Manager, error) { return nil, ErrUnsupported }
