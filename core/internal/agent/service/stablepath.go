package service

import (
	"errors"
	"strings"
)

// ErrTemporaryBinary means the binary runs from a place that goes away, so a
// registration pointing at it would break later.
var ErrTemporaryBinary = errors.New("move Queravue to the Applications folder, open it from there and enable the background agent again")

// CheckBinaryPath refuses macOS App Translocation paths and mounted volumes such as a DMG.
func CheckBinaryPath(goos, path string) error {
	if goos == "darwin" && (strings.Contains(path, "/AppTranslocation/") || strings.HasPrefix(path, "/Volumes/")) {
		return ErrTemporaryBinary
	}
	return nil
}
