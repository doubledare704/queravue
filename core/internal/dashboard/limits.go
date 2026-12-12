// Package dashboard holds the dashboard model, its file codec and tile
// execution (ADR 0037, 0038).
package dashboard

import (
	"time"

	"github.com/doubledare704/queravue/core/internal/workspace"
)

// FileSuffix marks a workspace file as a dashboard.
const FileSuffix = workspace.DashboardSuffix

// FormatVersion is the newest dashboard file format this core reads and writes.
const FormatVersion = 1

// File limits (ADR 0037 §10).
const (
	MaxTiles      = 64
	MaxFileBytes  = 256 << 10
	GridColumns   = 12
	MinTileWidth  = 2
	MinTileHeight = 2
)

// Tile run bounds (ADR 0038 §4, §5).
const (
	MaxRows           = 5000
	MaxResultBytes    = 2 << 20
	DefaultTimeout    = 30 * time.Second
	ProductionTimeout = 10 * time.Second
	MinTimeout        = time.Second
)

// Accumulate ring buffer sizes (ADR 0037 §5).
const (
	DefaultAccumulatePoints = 120
	MaxAccumulatePoints     = 720
)
