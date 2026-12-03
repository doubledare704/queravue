package tasks

import (
	"fmt"
	"path/filepath"
	"regexp"
	"strings"
	"time"
)

const defaultNameTemplate = "{job}-{datetime}.{ext}"

var (
	templateToken  = regexp.MustCompile(`\{[^{}]*\}`)
	unsafeNameRune = regexp.MustCompile(`[^\p{L}\p{N}._-]+`)
	knownTokens    = map[string]bool{"{job}": true, "{date}": true, "{datetime}": true, "{run}": true, "{ext}": true}
)

type nameParts struct {
	job, run, ext string
	at            time.Time
}

func checkNameTemplate(template string) error {
	if template == "" {
		return nil
	}
	for _, token := range templateToken.FindAllString(template, -1) {
		if !knownTokens[token] {
			return fmt.Errorf("unknown name template token %s", token)
		}
	}
	rest := templateToken.ReplaceAllString(template, "")
	if strings.ContainsAny(rest, "{}") {
		return fmt.Errorf("unbalanced braces in the name template")
	}
	if strings.ContainsAny(template, `/\`) {
		return fmt.Errorf("the name template is a file name, not a path")
	}
	return nil
}

func expandName(template string, p nameParts) (string, error) {
	if template == "" {
		template = defaultNameTemplate
	}
	if err := checkNameTemplate(template); err != nil {
		return "", err
	}
	values := map[string]string{
		"{job}": sanitizeNamePart(p.job), "{date}": p.at.Format("2006-01-02"), "{datetime}": p.at.Format("20060102-150405"),
		"{run}": sanitizeNamePart(p.run), "{ext}": p.ext,
	}
	name := templateToken.ReplaceAllStringFunc(template, func(token string) string { return values[token] })
	name = strings.Trim(name, ". ")
	if name == "" || name == "." || name == ".." || filepath.Base(name) != name {
		return "", fmt.Errorf("the name template produces no usable file name")
	}
	return name, nil
}

func sanitizeNamePart(s string) string {
	out := strings.Trim(unsafeNameRune.ReplaceAllString(s, "-"), "-.")
	if out == "" {
		return "job"
	}
	return out
}

// clashName inserts -n before the extension: report.csv, report-2.csv.
func clashName(name string, n int) string {
	ext := filepath.Ext(name)
	return fmt.Sprintf("%s-%d%s", strings.TrimSuffix(name, ext), n, ext)
}
