package syncpg

import (
	"context"
	"errors"
	"log/slog"
	"slices"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
)

// Reasons DropOrphan refuses a name.
var (
	ErrOrphanName          = errors.New("syncpg: not a Queravue slot or publication name")
	ErrOrphanOwned         = errors.New("syncpg: a sync job owns this slot")
	ErrOrphanActive        = errors.New("syncpg: the slot is in use")
	ErrOrphanOtherDatabase = errors.New("syncpg: the slot belongs to another database")
	ErrOrphanUnsupported   = errors.New("syncpg: orphans exist only on PostgreSQL sources")
)

// OrphanDrop asks to drop one orphan slot and its publication.
type OrphanDrop struct {
	SourceConnID        string
	Name                string
	Owned               []string
	Confirmed           bool
	ProductionConfirmed bool
}

// OrphanDropResult says whether the orphan is gone or which confirmation is missing.
type OrphanDropResult struct {
	Dropped                     bool
	State                       logical.OrphanState
	Production                  bool
	NeedsConfirmation           bool
	NeedsProductionConfirmation bool
}

// DropOrphan re-checks the name on the source and drops it after both confirmations.
func DropOrphan(ctx context.Context, conns *connections.Service, req OrphanDrop, log *slog.Logger) (OrphanDropResult, error) {
	if !logical.IsOrphanName(req.Name) {
		return OrphanDropResult{}, ErrOrphanName
	}
	if slices.Contains(req.Owned, req.Name) {
		return OrphanDropResult{}, ErrOrphanOwned
	}
	conn, err := conns.Get(ctx, req.SourceConnID)
	if err != nil {
		return OrphanDropResult{}, err
	}
	if conn.EngineID != "postgres" {
		return OrphanDropResult{}, ErrOrphanUnsupported
	}
	src, err := logical.Open(ctx, conns, req.SourceConnID, nil, log)
	if err != nil {
		return OrphanDropResult{}, err
	}
	defer func() {
		cctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), cleanupTimeout)
		defer cancel()
		_ = src.Close(cctx)
	}()
	state, err := src.InspectOrphan(ctx, req.Name)
	if err != nil {
		return OrphanDropResult{}, err
	}
	result := OrphanDropResult{State: state, Production: conn.Production}
	switch {
	case state.OtherDatabase:
		return result, ErrOrphanOtherDatabase
	case !state.Slot && !state.Publication:
		result.Dropped = true
		return result, nil
	case state.Active:
		return result, ErrOrphanActive
	case !req.Confirmed:
		result.NeedsConfirmation = true
		return result, nil
	case conn.Production && !req.ProductionConfirmed:
		result.NeedsProductionConfirmation = true
		return result, nil
	}
	if err := src.Drop(ctx, changesource.Spec{Handle: req.Name}); err != nil {
		return result, err
	}
	result.Dropped = true
	return result, nil
}
