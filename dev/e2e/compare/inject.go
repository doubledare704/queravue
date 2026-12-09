package main

import (
	"fmt"
	"os"
)

const failAtEnv = "QV_E2E_FAIL_AT"

// injectFailure aborts the sync gate at a named phase ("midstream": load running, agent alive;
// "killed": right after kill -9) to exercise the cleanup defers; see dev/e2e/compare/abort.sh.
func injectFailure(phase string) {
	if os.Getenv(failAtEnv) == phase {
		fail(fmt.Errorf("injected failure at %s", phase))
	}
}
