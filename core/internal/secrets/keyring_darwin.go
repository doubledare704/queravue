package secrets

import (
	"context"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"os/exec"
	"strings"
)

const (
	securityBinary       = "/usr/bin/security"
	hexEncodingPrefix    = "go-keyring-encoded:"
	base64EncodingPrefix = "go-keyring-base64:"
)

// GetContext reads through /usr/bin/security itself so that ending ctx kills
// the child; a locked keychain blocks it on a system dialog (spike S1).
func (Keyring) GetContext(ctx context.Context, ref string) (string, error) {
	//nolint:gosec // fixed binary; ref is one argv element, not a shell string
	out, err := exec.CommandContext(ctx, securityBinary, "find-generic-password", "-s", Service, "-wa", ref).CombinedOutput()
	if err != nil {
		if strings.Contains(string(out), "could not be found") {
			return "", ErrNotFound
		}
		return "", fmt.Errorf("secrets: get: %w: %s", err, strings.TrimSpace(string(out)))
	}
	return decodeKeychainOutput(strings.TrimSpace(string(out)))
}

func decodeKeychainOutput(s string) (string, error) {
	switch {
	case strings.HasPrefix(s, hexEncodingPrefix):
		dec, err := hex.DecodeString(s[len(hexEncodingPrefix):])
		return string(dec), wrapDecode(err)
	case strings.HasPrefix(s, base64EncodingPrefix):
		dec, err := base64.StdEncoding.DecodeString(s[len(base64EncodingPrefix):])
		return string(dec), wrapDecode(err)
	}
	return s, nil
}

func wrapDecode(err error) error {
	if err == nil {
		return nil
	}
	return errors.Join(errors.New("secrets: decode keychain value"), err)
}
