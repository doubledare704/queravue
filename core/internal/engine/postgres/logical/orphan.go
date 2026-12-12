package logical

import (
	"context"
	"strings"
)

const slotPrefix = "queravue_"

// OrphanState is what the source holds under one queravue_* name.
type OrphanState struct {
	Slot          bool
	Publication   bool
	Active        bool
	OtherDatabase bool
	RetainedBytes uint64
}

// IsOrphanName reports whether Queravue could have created name.
func IsOrphanName(name string) bool {
	return len(name) > len(slotPrefix) && strings.HasPrefix(name, slotPrefix) && SlotName(name) == name
}

// InspectOrphan reads the slot and publication called name in the connected database.
func (s *Source) InspectOrphan(ctx context.Context, name string) (OrphanState, error) {
	conn, err := s.sqlConn(ctx)
	if err != nil {
		return OrphanState{}, err
	}
	var state OrphanState
	var retained int64
	err = conn.QueryRow(ctx, `
		SELECT
			EXISTS (SELECT 1 FROM pg_replication_slots WHERE slot_name = $1 AND database = current_database()),
			EXISTS (SELECT 1 FROM pg_replication_slots WHERE slot_name = $1 AND database IS DISTINCT FROM current_database()),
			EXISTS (SELECT 1 FROM pg_replication_slots WHERE slot_name = $1 AND active),
			COALESCE((SELECT GREATEST(COALESCE(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)::bigint, 0), 0)
				FROM pg_replication_slots WHERE slot_name = $1 AND database = current_database()), 0),
			EXISTS (SELECT 1 FROM pg_publication WHERE pubname = $1)`,
		name,
	).Scan(&state.Slot, &state.OtherDatabase, &state.Active, &retained, &state.Publication)
	if err != nil {
		return OrphanState{}, classifyPG(engineID, "inspect orphan", err, s.cfg.Secret)
	}
	state.RetainedBytes = uint64(retained) //nolint:gosec // clamped via GREATEST(..., 0)
	return state, nil
}
