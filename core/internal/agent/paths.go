// Package agent holds the names and defaults of the background agent
// (ADR 0028, 0029).
package agent

import (
	"os"
	"time"
)

// Names of the run directory and its files.
const (
	RunDirName         = "run"
	LockFileName       = "agent.lock"
	DescriptorFileName = "agent.json"
	TokenFileName      = "agent.token"
	SocketFileName     = "queravued.sock"
	LogDirName         = "logs"
	LogFileName        = "agent.log"
)

// File modes of the run directory and its secrets.
const (
	RunDirMode os.FileMode = 0o700
	FileMode   os.FileMode = 0o600
)

// Defaults from ADR 0028.
const (
	LeaseGrace         = 10 * time.Second
	DrainTimeout       = 60 * time.Second
	ServiceStartWait   = 5 * time.Second
	LogMaxBytes        = 5 << 20
	LogRotatedFiles    = 3
	AlreadyRunningCode = 75
)

// EnvDisable set to "off" disables agent discovery in the UI.
const EnvDisable = "QUERAVUE_AGENT"
