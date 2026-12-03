package redact_test

import (
	"strings"
	"testing"

	"github.com/doubledare704/queravue/core/internal/redact"
)

func TestSecretsRemovesCredentialsAndLocations(t *testing.T) {
	got := redact.Secrets("dial mongodb+srv://u:p@host/db failed\n token=abc  Password: 'x y' at C:\\Users\\a\\b.sql and /var/lib/app/data.db")
	for _, leak := range []string{"mongodb", "u:p", "abc", "x y", `C:\Users`, "/var/lib"} {
		if strings.Contains(got, leak) {
			t.Errorf("%q leaks %q", got, leak)
		}
	}
}

func TestMessageCutsAtLimit(t *testing.T) {
	if n := len([]rune(redact.Message(strings.Repeat("é", 500)))); n != redact.MaxMessageRunes+1 {
		t.Fatalf("runes = %d", n)
	}
	if redact.Message("short") != "short" {
		t.Fatal("short messages must pass through")
	}
}
