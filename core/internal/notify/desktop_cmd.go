package notify

// osascriptArgs passes title and body as argv items so that no text is parsed
// as AppleScript.
func osascriptArgs(title, body string) []string {
	return []string{
		"-e", "on run argv",
		"-e", "display notification (item 1 of argv) with title (item 2 of argv)",
		"-e", "end run",
		body, title,
	}
}
