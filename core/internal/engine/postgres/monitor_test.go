package postgres

import "testing"

func TestPostgresMonitorMajorVersion(t *testing.T) {
	for _, tc := range []struct {
		version string
		major   int
	}{{"16.9", 16}, {"17.11 (Debian)", 17}, {"17 (Debian)", 17}, {"17rc1", 17}, {"18beta1", 18}, {"", 0}} {
		if got := postgresMajorVersion(tc.version); got != tc.major {
			t.Errorf("major version of %q = %d, want %d", tc.version, got, tc.major)
		}
	}
}
