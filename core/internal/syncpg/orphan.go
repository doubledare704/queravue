package syncpg

import (
	"context"
	"errors"
	"log/slog"
	"slices"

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
	// SourceRevision is the connections.Connection revision the confirmations were given for.
	SourceRevision string
	ForgetMissing  bool
}

// OrphanDropResult says whether the orphan is gone or which confirmation is missing.
type OrphanDropResult struct {
	Dropped                     bool
	State                       logical.OrphanState
	Production                  bool
	SourceRevision              string
	NeedsConfirmation           bool
	NeedsProductionConfirmation bool
	// SourceChanged means the confirmations were given for another revision of the connection.
	SourceChanged bool
	// Missing means the source holds nothing under the name; the record is kept unless Forget is set.
	Missing bool
	Forget  bool
}

// DropOrphan re-checks the name on the source and drops it after both confirmations.
// The production flag and the dialed endpoint come from the same read of the connection.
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
	src, err := logical.OpenConnection(ctx, conns, conn, nil, log)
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
	revision := conn.Revision()
	confirmedHere := req.SourceRevision == revision
	result := OrphanDropResult{State: state, Production: conn.Production, SourceRevision: revision}
	switch {
	case state.OtherDatabase:
		return result, ErrOrphanOtherDatabase
	case !state.Slot && !state.Publication:
		result.Missing = true
		result.Forget = req.ForgetMissing && confirmedHere
		return result, nil
	case state.Active:
		return result, ErrOrphanActive
	case !req.Confirmed:
		result.NeedsConfirmation = true
		return result, nil
	case !confirmedHere:
		result.SourceChanged = true
		return result, nil
	case conn.Production && !req.ProductionConfirmed:
		result.NeedsProductionConfirmation = true
		return result, nil
	}
	if err := src.DropOrphan(ctx, req.Name, state); err != nil {
		return result, err
	}
	result.Dropped = true
	return result, nil
}
