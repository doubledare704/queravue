package notify_test

import (
	"testing"

	"github.com/doubledare704/queravue/core/internal/notify"
)

func TestDesktopCommandsPassTextAsData(t *testing.T) {
	args := notify.OsascriptArgsForTest(`x" & (do shell script "id") & "`, "body")
	for _, a := range args[:6] {
		if a != "-e" && a != "on run argv" && a != "display notification (item 1 of argv) with title (item 2 of argv)" && a != "end run" {
			t.Fatalf("script text depends on the notification: %q", a)
		}
	}
	if args[len(args)-1] != `x" & (do shell script "id") & "` || args[len(args)-2] != "body" {
		t.Fatalf("args %q", args)
	}
}
