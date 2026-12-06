package logical

import (
	"context"
	"errors"
	"fmt"
	"strconv"
	"strings"

	"github.com/jackc/pglogrepl"
	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

const maxIdentBytes = 63

// SlotName returns a valid lowercase PostgreSQL identifier prefixed with queravue_.
func SlotName(handle string) string {
	h := strings.ToLower(strings.TrimSpace(handle))
	if h == "" {
		h = "sync"
	}
	var b strings.Builder
	if !strings.HasPrefix(h, "queravue_") {
		b.WriteString("queravue_")
	}
	for _, r := range h {
		switch {
		case r >= 'a' && r <= 'z', r >= '0' && r <= '9', r == '_':
			b.WriteRune(r)
		default:
			b.WriteByte('_')
		}
		if b.Len() >= maxIdentBytes {
			break
		}
	}
	return b.String()
}

// Snapshot creates the publication and logical replication slot with
// EXPORT_SNAPSHOT, returning the snapshot name and consistent point.
func (s *Source) Snapshot(ctx context.Context, spec changesource.Spec) (changesource.Snapshot, error) {
	if len(spec.Tables) == 0 {
		return changesource.Snapshot{}, engine.Errorf(engine.KindInvalidConfig, engineID, "snapshot", "at least one table is required")
	}
	handle := SlotName(spec.Handle)

	conn, err := s.sqlConn(ctx)
	if err != nil {
		return changesource.Snapshot{}, err
	}

	if err := s.recordExpectedColumns(ctx, conn, spec.Tables); err != nil {
		return changesource.Snapshot{}, err
	}

	pubIdent := sqldialect.Postgres.QuoteIdent(handle)
	tableList := make([]string, len(spec.Tables))
	for i, raw := range spec.Tables {
		t := normTable(raw)
		tableList[i] = sqldialect.Postgres.QualifyTable(t.Schema, t.Name)
	}
	if _, err := conn.Exec(ctx, "DROP PUBLICATION IF EXISTS "+pubIdent); err != nil {
		return changesource.Snapshot{}, classifyPG(engineID, "drop publication", err, s.cfg.Secret)
	}
	createPub := fmt.Sprintf("CREATE PUBLICATION %s FOR TABLE %s", pubIdent, strings.Join(tableList, ", "))
	if serverVersionNum(ctx, conn) >= 130000 {
		createPub += " WITH (publish_via_partition_root = true)"
	}
	if _, err := conn.Exec(ctx, createPub); err != nil {
		return changesource.Snapshot{}, classifyPG(engineID, "create publication", err, s.cfg.Secret)
	}

	// If a stale slot with this name exists, drop it before creating a fresh snapshot.
	if _, err := conn.Exec(ctx, "SELECT pg_drop_replication_slot($1) WHERE EXISTS (SELECT 1 FROM pg_replication_slots WHERE slot_name = $1)", handle); err != nil {
		dropPubOnFailure(ctx, conn, pubIdent)
		return changesource.Snapshot{}, classifyPG(engineID, "drop stale replication slot", err, s.cfg.Secret)
	}

	repl, err := s.openReplConn(ctx)
	if err != nil {
		dropPubOnFailure(ctx, conn, pubIdent)
		return changesource.Snapshot{}, err
	}

	res, err := pglogrepl.CreateReplicationSlot(ctx, repl, handle, "pgoutput", pglogrepl.CreateReplicationSlotOptions{
		SnapshotAction: "EXPORT_SNAPSHOT",
	})
	if err != nil {
		closeCtx, cancel := context.WithTimeout(context.WithoutCancel(ctx), closeTimeout)
		defer cancel()
		_ = repl.Close(closeCtx)
		dropPubOnFailure(ctx, conn, pubIdent)
		return changesource.Snapshot{}, classifyPG(engineID, "create replication slot", err, s.cfg.Secret)
	}

	// Keep the replication connection open so PostgreSQL preserves the exported
	// snapshot until Stream starts or Close is called.
	s.mu.Lock()
	oldRepl := s.repl
	s.repl = repl
	s.mu.Unlock()
	if oldRepl != nil {
		closeCtx, cancel := context.WithTimeout(context.Background(), closeTimeout)
		defer cancel()
		_ = oldRepl.Close(closeCtx)
	}

	return changesource.Snapshot{
		Handle:     handle,
		ReadHandle: res.SnapshotName,
		Start:      changesource.Checkpoint(res.ConsistentPoint),
	}, nil
}

func serverVersionNum(ctx context.Context, conn *pgx.Conn) int {
	var raw string
	if err := conn.QueryRow(ctx, "SHOW server_version_num").Scan(&raw); err != nil {
		return 0
	}
	n, _ := strconv.Atoi(strings.TrimSpace(raw))
	return n
}

func dropPubOnFailure(ctx context.Context, conn *pgx.Conn, pubIdent string) {
	cctx, cancel := context.WithTimeout(context.WithoutCancel(ctx), closeTimeout)
	defer cancel()
	_, _ = conn.Exec(cctx, "DROP PUBLICATION IF EXISTS "+pubIdent)
}

func (s *Source) recordExpectedColumns(ctx context.Context, conn *pgx.Conn, tables []changesource.Table) error {
	for _, raw := range tables {
		t := normTable(raw)
		rows, err := conn.Query(ctx, `
			SELECT a.attname
			FROM pg_attribute a
			JOIN pg_class c ON c.oid = a.attrelid
			JOIN pg_namespace n ON n.oid = c.relnamespace
			WHERE n.nspname = $1 AND c.relname = $2
			  AND a.attnum > 0 AND NOT a.attisdropped AND a.attgenerated = ''
			ORDER BY a.attnum`,
			t.Schema, t.Name,
		)
		if err != nil {
			return classifyPG(engineID, "inspect source columns", err, s.cfg.Secret)
		}
		var cols []string
		for rows.Next() {
			var name string
			if err := rows.Scan(&name); err != nil {
				rows.Close()
				return classifyPG(engineID, "scan source columns", err, s.cfg.Secret)
			}
			cols = append(cols, name)
		}
		if err := rows.Err(); err != nil {
			rows.Close()
			return classifyPG(engineID, "read source columns", err, s.cfg.Secret)
		}
		rows.Close()

		s.mu.Lock()
		if len(s.expectedCols[t]) == 0 {
			s.expectedCols[t] = cols
		}
		s.mu.Unlock()
	}
	return nil
}

// RetainedBytes reports pg_current_wal_lsn() - restart_lsn for the job's slot.
// A missing or invalidated slot returns changesource.ErrRecopyRequired.
func (s *Source) RetainedBytes(ctx context.Context, spec changesource.Spec) (uint64, error) {
	conn, err := s.sqlConn(ctx)
	if err != nil {
		return 0, err
	}
	handle := SlotName(spec.Handle)
	var diff int64
	var walStatus string
	err = conn.QueryRow(ctx, `
		SELECT GREATEST(COALESCE(pg_wal_lsn_diff(pg_current_wal_lsn(), restart_lsn)::bigint, 0), 0),
		       COALESCE(wal_status, '')
		FROM pg_replication_slots
		WHERE slot_name = $1`,
		handle,
	).Scan(&diff, &walStatus)
	if err != nil {
		if errors.Is(err, pgx.ErrNoRows) {
			return 0, changesource.ErrRecopyRequired
		}
		return 0, classifyPG(engineID, "retained wal", err, s.cfg.Secret)
	}
	if walStatus == "lost" {
		return 0, changesource.ErrRecopyRequired
	}
	return uint64(diff), nil //nolint:gosec // clamped via GREATEST(..., 0)
}

// Drop removes the logical replication slot and publication created for spec.
func (s *Source) Drop(ctx context.Context, spec changesource.Spec) error {
	handle := SlotName(spec.Handle)

	s.mu.Lock()
	repl := s.repl
	s.repl = nil
	s.mu.Unlock()
	if repl != nil {
		closeCtx, cancel := context.WithTimeout(context.Background(), closeTimeout)
		defer cancel()
		_ = repl.Close(closeCtx)
	}

	conn, err := s.sqlConn(ctx)
	if err != nil {
		return err
	}
	_, err = conn.Exec(ctx, `
		SELECT pg_drop_replication_slot($1)
		WHERE EXISTS (SELECT 1 FROM pg_replication_slots WHERE slot_name = $1)`, handle)
	if err != nil {
		return classifyPG(engineID, "drop replication slot", err, s.cfg.Secret)
	}
	pubIdent := sqldialect.Postgres.QuoteIdent(handle)
	if _, err := conn.Exec(ctx, "DROP PUBLICATION IF EXISTS "+pubIdent); err != nil {
		return classifyPG(engineID, "drop publication", err, s.cfg.Secret)
	}
	return nil
}
