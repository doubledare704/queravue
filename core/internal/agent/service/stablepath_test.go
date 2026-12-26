package service

import (
	"errors"
	"testing"
)

func TestCheckBinaryPath(t *testing.T) {
	const inApp = "Queravue.app/Contents/MacOS/queravued"
	cases := []struct {
		name, goos, path string
		refused          bool
	}{
		{"applications", "darwin", "/Applications/" + inApp, false},
		{"user applications", "darwin", "/Users/a/Applications/" + inApp, false},
		{"translocated", "darwin", "/private/var/folders/x/T/AppTranslocation/1234/d/" + inApp, true},
		{"disk image", "darwin", "/Volumes/Queravue/" + inApp, true},
		{"similar name", "darwin", "/Users/a/Volumes/" + inApp, false},
		{"linux", "linux", "/Volumes/queravued", false},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			err := CheckBinaryPath(tc.goos, tc.path)
			if got := errors.Is(err, ErrTemporaryBinary); got != tc.refused {
				t.Fatalf("CheckBinaryPath(%q, %q) = %v, refused want %v", tc.goos, tc.path, err, tc.refused)
			}
		})
	}
}

func TestStableBinary(t *testing.T) {
	const inside = "/tmp/.mount_Qa1/usr/bin/queravued"
	const appImage = "/home/a/Queravue.AppImage"
	cases := []struct{ name, path, appDir, appImage, want string }{
		{"inside appimage", inside, "/tmp/.mount_Qa1", appImage, appImage},
		{"no appimage", inside, "", "", inside},
		{"another appimage's environment", "/opt/queravue/queravued", "/tmp/.mount_Zz9", appImage, "/opt/queravue/queravued"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if got := StableBinary(tc.path, tc.appDir, tc.appImage); got != tc.want {
				t.Fatalf("StableBinary = %q, want %q", got, tc.want)
			}
		})
	}
}
