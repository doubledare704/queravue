// Command compare drives the Iteration 16 exit tests: Gate 1 (make test-e2e-compare:
// schema and data compare with apply) and Gate 2 (make test-e2e-sync: real-time sync
// through the background agent, kill -9 recovery).
//
// Everything runs against scratch databases (qv_cmp_*, qv_sync_*) with a throwaway
// config dir; see dev/e2e/README.md for ports and volumes.
package main

import (
	"flag"
	"fmt"
	"os"
)

func main() {
	repo := flag.String("repo", ".", "repository root")
	gate := flag.String("gate", "", "compare (Gate 1) or sync (Gate 2)")
	keep := flag.Bool("keep", false, "keep the temp dir")
	flag.Parse()
	root, err := os.MkdirTemp("", "qv-iter16-e2e-")
	if err != nil {
		fail(err)
	}
	env := &testEnv{repo: *repo, root: root, canary: newCanary()}
	switch *gate {
	case "compare":
		err = runCompare(env)
	case "sync":
		err = runSync(env)
	default:
		err = fmt.Errorf("-gate must be compare or sync")
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "FAIL:", err)
		*keep = true
		fmt.Fprintln(os.Stderr, "kept", root)
		os.Exit(1)
	}
}

func fail(err error) {
	fmt.Fprintln(os.Stderr, "FAIL:", err)
	os.Exit(1)
}
