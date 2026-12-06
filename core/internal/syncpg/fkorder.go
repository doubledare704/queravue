package syncpg

import (
	"context"
	"fmt"
	"slices"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

// CopyWave is a group of target tables that can be copied together.
// Waves execute sequentially (parents first); tables within a wave are independent
// unless DeferConstraints is true for a deferrable foreign-key cycle.
type CopyWave struct {
	Tables           []*ResolvedTable
	DeferConstraints bool
}

// ForeignKeyEdge describes one foreign key between two target tables.
type ForeignKeyEdge struct {
	ConstraintName string
	Child          changesource.Table
	Parent         changesource.Table
	Deferrable     bool
}

// OrderByForeignKeys queries target foreign keys and orders resolved tables
// into waves (parents before children).
func OrderByForeignKeys(ctx context.Context, dstConn *pgx.Conn, tables []*ResolvedTable) ([]CopyWave, error) {
	edges, err := loadTargetForeignKeys(ctx, dstConn, tables)
	if err != nil {
		return nil, err
	}
	return BuildCopyWaves(tables, edges)
}

// BuildCopyWaves orders tables into topological waves given target FK edges.
func BuildCopyWaves(tables []*ResolvedTable, edges []ForeignKeyEdge) ([]CopyWave, error) {
	if len(tables) == 0 {
		return nil, nil
	}
	byTarget := make(map[changesource.Table]*ResolvedTable, len(tables))
	for _, rt := range tables {
		byTarget[normTable(rt.Target)] = rt
	}

	indeg := make(map[changesource.Table]int, len(tables))
	children := make(map[changesource.Table][]changesource.Table, len(tables))
	selfDefer := make(map[changesource.Table]bool)
	seenEdge := make(map[[2]changesource.Table]bool)
	var relevant []ForeignKeyEdge

	for _, e := range edges {
		child := normTable(e.Child)
		parent := normTable(e.Parent)
		if byTarget[child] == nil || byTarget[parent] == nil {
			continue
		}
		if child == parent {
			if !e.Deferrable {
				return nil, nonDeferrableCycleError(e)
			}
			selfDefer[child] = true
			continue
		}
		relevant = append(relevant, ForeignKeyEdge{
			ConstraintName: e.ConstraintName,
			Child:          child,
			Parent:         parent,
			Deferrable:     e.Deferrable,
		})
		pair := [2]changesource.Table{parent, child}
		if !seenEdge[pair] {
			seenEdge[pair] = true
			indeg[child]++
			children[parent] = append(children[parent], child)
		}
	}

	remaining := make(map[changesource.Table]bool, len(tables))
	for _, rt := range tables {
		remaining[normTable(rt.Target)] = true
	}

	var waves []CopyWave
	for len(remaining) > 0 {
		var ready []*ResolvedTable
		for tbl := range remaining {
			if indeg[tbl] == 0 {
				ready = append(ready, byTarget[tbl])
			}
		}
		if len(ready) == 0 {
			// Remaining tables form a cycle; allowed only if all FKs in the cycle are DEFERRABLE.
			var cycleTables []*ResolvedTable
			for tbl := range remaining {
				cycleTables = append(cycleTables, byTarget[tbl])
			}
			sortResolvedTables(cycleTables)
			for _, e := range relevant {
				if remaining[e.Child] && remaining[e.Parent] && !e.Deferrable {
					return nil, nonDeferrableCycleError(e)
				}
			}
			waves = append(waves, CopyWave{Tables: cycleTables, DeferConstraints: true})
			break
		}

		sortResolvedTables(ready)
		var normal, deferred []*ResolvedTable
		for _, rt := range ready {
			t := normTable(rt.Target)
			delete(remaining, t)
			for _, ch := range children[t] {
				indeg[ch]--
			}
			if selfDefer[t] {
				deferred = append(deferred, rt)
			} else {
				normal = append(normal, rt)
			}
		}
		if len(normal) > 0 {
			waves = append(waves, CopyWave{Tables: normal})
		}
		if len(deferred) > 0 {
			waves = append(waves, CopyWave{Tables: deferred, DeferConstraints: true})
		}
	}
	return waves, nil
}

func sortResolvedTables(tables []*ResolvedTable) {
	slices.SortFunc(tables, func(a, b *ResolvedTable) int {
		if a.Target.Schema != b.Target.Schema {
			if a.Target.Schema < b.Target.Schema {
				return -1
			}
			return 1
		}
		if a.Target.Name < b.Target.Name {
			return -1
		}
		if a.Target.Name > b.Target.Name {
			return 1
		}
		return 0
	})
}

func nonDeferrableCycleError(e ForeignKeyEdge) error {
	qChild := sqldialect.Postgres.QualifyTable(e.Child.Schema, e.Child.Name)
	return &PreflightFailure{
		Kind: ErrKindPreflightFailed,
		Message: fmt.Sprintf("foreign key cycle on %s via non-deferrable constraint %q",
			qChild, e.ConstraintName),
		Hint: fmt.Sprintf("Run ALTER TABLE %s ALTER CONSTRAINT %s DEFERRABLE INITIALLY IMMEDIATE;",
			qChild, sqldialect.Postgres.QuoteIdent(e.ConstraintName)),
	}
}

func loadTargetForeignKeys(ctx context.Context, dstConn *pgx.Conn, tables []*ResolvedTable) ([]ForeignKeyEdge, error) {
	if len(tables) == 0 {
		return nil, nil
	}
	schemas := make([]string, len(tables))
	names := make([]string, len(tables))
	for i, rt := range tables {
		t := normTable(rt.Target)
		schemas[i] = t.Schema
		names[i] = t.Name
	}

	rows, err := dstConn.Query(ctx, `
		SELECT c.conname,
		       cn.nspname,
		       cl.relname,
		       fn.nspname,
		       fl.relname,
		       c.condeferrable
		FROM pg_constraint c
		JOIN pg_class cl ON cl.oid = c.conrelid
		JOIN pg_namespace cn ON cn.oid = cl.relnamespace
		JOIN pg_class fl ON fl.oid = c.confrelid
		JOIN pg_namespace fn ON fn.oid = fl.relnamespace
		WHERE c.contype = 'f'
		  AND (cn.nspname, cl.relname) IN (SELECT unnest($1::text[]), unnest($2::text[]))`,
		schemas, names,
	)
	if err != nil {
		return nil, fmt.Errorf("syncpg: query target foreign keys: %w", err)
	}
	defer rows.Close()

	var edges []ForeignKeyEdge
	for rows.Next() {
		var e ForeignKeyEdge
		if err := rows.Scan(&e.ConstraintName, &e.Child.Schema, &e.Child.Name, &e.Parent.Schema, &e.Parent.Name, &e.Deferrable); err != nil {
			return nil, fmt.Errorf("syncpg: scan target foreign key: %w", err)
		}
		edges = append(edges, e)
	}
	if err := rows.Err(); err != nil {
		return nil, fmt.Errorf("syncpg: iterate target foreign keys: %w", err)
	}
	return edges, nil
}
