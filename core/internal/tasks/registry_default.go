package tasks

// DefaultRunners returns the job runners of this build, in registration order.
// Each kind appends one line.
func DefaultRunners(d RunnerDeps) []Runner {
	runners := []Runner{}
	runners = append(runners, NewExportRunner(d))
	runners = append(runners, NewScriptRunner(d.Connections, d.Workspace))
	runners = append(runners, NewImportRunner(d))
	runners = append(runners, NewCompareRunner(d))
	runners = append(runners, newSyncRunner(d))
	return runners
}
