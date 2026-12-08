package syncpg

import (
	"context"
	"errors"
	"fmt"
	"slices"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
)

// Session owns the PostgreSQL source and target connections for an attempt.
type Session struct {
	*logical.Source
	target         *logical.Source
	srcSQL, dstSQL *pgx.Conn
	tables         []*ResolvedTable
	waves          []CopyWave
	applier        *Applier
}

// OpenSession resolves mappings and target foreign-key order before creating a slot.
func OpenSession(ctx context.Context, conns *connections.Service, sourceID, targetID string, pairs []TablePair, replay bool) (_ *Session, err error) {
	s := &Session{}
	defer func() {
		if err != nil {
			_ = s.Close(context.WithoutCancel(ctx))
		}
	}()
	if s.Source, err = logical.Open(ctx, conns, sourceID, nil, nil); err != nil {
		return nil, err
	}
	if s.target, err = logical.Open(ctx, conns, targetID, nil, nil); err != nil {
		return nil, err
	}
	if s.srcSQL, err = s.OpenSQLConn(ctx); err != nil {
		return nil, err
	}
	if s.dstSQL, err = s.target.OpenSQLConn(ctx); err != nil {
		return nil, err
	}
	pairs = normalizePairs(nil, pairs)
	if err = rejectSharedTables(ctx, s.srcSQL, s.dstSQL, pairs); err != nil {
		return nil, err
	}
	if s.tables, err = ResolveMappings(ctx, s.srcSQL, s.dstSQL, pairs); err != nil {
		return nil, err
	}
	if s.waves, err = OrderByForeignKeys(ctx, s.dstSQL, s.tables); err != nil {
		return nil, err
	}
	columns := make(map[changesource.Table][]string, len(s.tables))
	keys := make(map[changesource.Table][]string, len(s.tables))
	for _, rt := range s.tables {
		columns[rt.Source] = rt.AllSourceColumns
		keys[rt.Source] = rt.SourceKeyColumns
	}
	s.SetExpectedColumns(columns)
	s.SetTableKeys(keys)
	s.applier, err = NewApplier(ApplierConfig{TargetConn: s.dstSQL, SourceConn: s.srcSQL, ReplayDeletes: replay, Tables: s.tables})
	return s, err
}

// Copy writes the snapshot without removing existing target-only rows.
func (s *Session) Copy(ctx context.Context, snapshot changesource.Snapshot) (uint64, error) {
	return s.Reconcile(ctx, snapshot, false)
}

func rejectSharedTables(ctx context.Context, src, dst *pgx.Conn, pairs []TablePair) error {
	var targets []changesource.Table
	for _, pair := range pairs {
		targets = append(targets, pair.Target)
	}
	if !slices.ContainsFunc(pairs, func(pair TablePair) bool { return slices.Contains(targets, pair.Source) }) {
		return nil
	}
	server := func(c *pgx.Conn) (string, error) {
		var address string
		err := c.QueryRow(ctx, `SELECT concat_ws(':', current_database(), pg_postmaster_start_time() AT TIME ZONE 'UTC')`).Scan(&address)
		if err != nil {
			return "", fmt.Errorf("syncpg: identify connected database: %w", err)
		}
		return address, nil
	}
	a, err := server(src)
	if err != nil {
		return err
	}
	b, err := server(dst)
	if err != nil {
		return err
	}
	if a == b {
		return &PreflightFailure{Kind: ErrKindInvalid, Message: "source and target tables overlap in the same database"}
	}
	return nil
}

// Apply returns committed counts and leaves checkpointing to the runner.
func (s *Session) Apply(ctx context.Context, tx changesource.Transaction) (uint64, uint64, error) {
	before := s.applier.Stats()
	if err := s.applier.ApplyTransaction(ctx, tx); err != nil {
		return 0, 0, err
	}
	if err := s.applier.Flush(ctx); err != nil {
		return 0, 0, err
	}
	after := s.applier.Stats()
	return after.Applied - before.Applied, after.SkippedDeletes - before.SkippedDeletes, nil
}

// AdvanceSequences makes explicit replicated IDs visible to target sequences.
func (s *Session) AdvanceSequences(ctx context.Context) error {
	return AdvanceSequences(ctx, s.dstSQL, s.tables)
}

// Close releases the SQL, replication and tunneled connections.
func (s *Session) Close(ctx context.Context) error {
	closePGX(s.srcSQL)
	closePGX(s.dstSQL)
	var err error
	if s.target != nil {
		err = s.target.Close(ctx)
	}
	if s.Source != nil {
		err = errors.Join(err, s.Source.Close(ctx))
	}
	return err
}
