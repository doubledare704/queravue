package tasks

// RunnerDeps are the services the built-in runners use.
type RunnerDeps struct {
	Connections ScriptConnections
	Files       ScriptFiles
}

// DefaultRunners returns the runners of this build, in registration order.
func DefaultRunners(deps RunnerDeps) []Runner {
	return []Runner{
		NewScriptRunner(deps.Connections, deps.Files),
	}
}
