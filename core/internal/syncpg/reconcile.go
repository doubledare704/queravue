package syncpg

import (
	"context"
	"fmt"
	"slices"
	"strings"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

// Reconcile stages an exported snapshot on the target for both foreign-key-ordered passes.
func (s *Session) Reconcile(ctx context.Context, snap changesource.Snapshot, replay bool) (uint64, error) {
	src, err := s.srcSQL.BeginTx(ctx, pgx.TxOptions{IsoLevel: pgx.RepeatableRead, AccessMode: pgx.ReadOnly})
	if err != nil {
		return 0, fmt.Errorf("syncpg: reconcile snapshot: %w", err)
	}
	defer rollbackPGX(src)
	if _, err = src.Exec(ctx, "SET TRANSACTION SNAPSHOT "+quoteLiteral(snap.ReadHandle)); err != nil {
		return 0, fmt.Errorf("syncpg: reconcile snapshot: %w", err)
	}
	dst, err := s.dstSQL.Begin(ctx)
	if err != nil {
		return 0, fmt.Errorf("syncpg: reconcile snapshot: %w", err)
	}
	defer rollbackPGX(dst)
	var tables []*ResolvedTable
	for _, wave := range s.waves {
		tables = append(tables, wave.Tables...)
		if wave.DeferConstraints {
			if _, err = dst.Exec(ctx, "SET CONSTRAINTS ALL DEFERRED"); err != nil {
				return 0, fmt.Errorf("syncpg: reconcile snapshot: %w", err)
			}
		}
	}
	var count uint64
	for i, t := range tables {
		temp := stageName(i)
		cols := columnList(t.TargetColumns)
		qtable := sqldialect.Postgres.QualifyTable(t.Target.Schema, t.Target.Name)
		if _, err = dst.Exec(ctx, "CREATE TEMP TABLE "+temp+" ON COMMIT DROP AS SELECT "+cols+" FROM "+qtable+" WITH NO DATA"); err != nil {
			return 0, fmt.Errorf("syncpg: reconcile snapshot: %w", err)
		}
		rows, err := src.Query(ctx, buildSelectSQL(t))
		if err != nil {
			return 0, fmt.Errorf("syncpg: reconcile snapshot: %w", err)
		}
		n, err := dst.CopyFrom(ctx, pgx.Identifier{"pg_temp", temp}, t.TargetColumns, pgx.CopyFromFunc(func() ([]any, error) {
			if rows.Next() {
				values, err := rows.Values()
				if err != nil {
					return nil, fmt.Errorf("syncpg: decode snapshot row: %w", err)
				}
				return values, nil
			}
			if err := rows.Err(); err != nil {
				return nil, fmt.Errorf("syncpg: read snapshot: %w", err)
			}
			return nil, nil
		}))
		rows.Close()
		if err != nil {
			return 0, fmt.Errorf("syncpg: reconcile snapshot: %w", err)
		}
		count += uint64(n) //nolint:gosec // COPY reports a nonnegative row count.
		if _, err = dst.Exec(ctx, "CREATE UNIQUE INDEX ON pg_temp."+temp+" ("+columnList(t.TargetKeyColumns)+")"); err != nil {
			return 0, fmt.Errorf("syncpg: reconcile snapshot: %w", err)
		}
	}
	if replay {
		for i := len(tables) - 1; i >= 0; i-- {
			t := tables[i]
			sql := "DELETE FROM " + sqldialect.Postgres.QualifyTable(t.Target.Schema, t.Target.Name) + " AS d WHERE NOT EXISTS (SELECT 1 FROM pg_temp." + stageName(i) + " AS s WHERE " + keyMatch(t.TargetKeyColumns) + ")"
			if _, err = dst.Exec(ctx, sql); err != nil {
				return 0, fmt.Errorf("syncpg: reconcile snapshot: %w", err)
			}
		}
	}
	for i, t := range tables {
		cols := columnList(t.TargetColumns)
		qtable := sqldialect.Postgres.QualifyTable(t.Target.Schema, t.Target.Name)
		var updates, changed []string
		for _, name := range t.TargetColumns {
			if slices.Contains(t.TargetKeyColumns, name) {
				continue
			}
			col := sqldialect.Postgres.QuoteIdent(name)
			updates = append(updates, col+"=EXCLUDED."+col)
			changed = append(changed, "to_jsonb(d."+col+") IS DISTINCT FROM to_jsonb(EXCLUDED."+col+")")
		}
		action := "DO NOTHING"
		if len(updates) > 0 {
			action = "DO UPDATE SET " + strings.Join(updates, ",") + " WHERE " + strings.Join(changed, " OR ")
		}
		sql := "INSERT INTO " + qtable + " AS d (" + cols + ") OVERRIDING SYSTEM VALUE SELECT " + cols + " FROM pg_temp." + stageName(i) + " WHERE true ON CONFLICT (" + columnList(t.TargetKeyColumns) + ") " + action
		if _, err = dst.Exec(ctx, sql); err != nil {
			return 0, s.applier.classifyWriteError(err)
		}
	}
	if err = dst.Commit(ctx); err != nil {
		return 0, fmt.Errorf("syncpg: reconcile snapshot: %w", err)
	}
	return count, s.AdvanceSequences(ctx)
}
func stageName(i int) string { return fmt.Sprintf("queravue_sync_%d", i) }
func columnList(names []string) string {
	cols := make([]string, len(names))
	for i, name := range names {
		cols[i] = sqldialect.Postgres.QuoteIdent(name)
	}
	return strings.Join(cols, ",")
}
func keyMatch(names []string) string {
	parts := make([]string, len(names))
	for i, name := range names {
		col := sqldialect.Postgres.QuoteIdent(name)
		parts[i] = "d." + col + "=s." + col
	}
	return strings.Join(parts, " AND ")
}
