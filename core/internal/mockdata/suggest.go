package mockdata

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// TableSuggestion holds the suggested target specs, detected cycles, and warnings for a set of tables.
type TableSuggestion struct {
	Targets  []TargetSpec
	Cycles   []Cycle
	Warnings []string
}

// SuggestTables inspects table schemas and optional relation graphs to build ordered target specs.
// If inspecting a specific table fails, the second return value identifies that table.
func SuggestTables(
	ctx context.Context,
	conn engine.Conn,
	si engine.SchemaInspector,
	refs []TargetRef,
	rows uint64,
	now time.Time,
) (TableSuggestion, *TargetRef, error) {
	selected := make(map[string]bool, len(refs))
	for _, r := range refs {
		if r.Name == "" {
			return TableSuggestion{}, nil, parseErr(nil, "", "table reference requires a table name")
		}
		selected[r.Key()] = true
	}

	var ordered []TargetRef
	var cycles []Cycle
	extraFKsByTable := map[string][]engine.ForeignKeyDef{}
	referencedColsByTable := map[string]map[string]bool{}

	rl, hasGraph := engine.As[engine.RelationLister](conn)
	if hasGraph {
		relInfos, extraFKs, refCols, err := collectGraphRelations(ctx, rl, refs, selected)
		if err != nil {
			return TableSuggestion{}, nil, err
		}
		extraFKsByTable = extraFKs
		referencedColsByTable = refCols
		ordered, cycles = PlanTables(refs, relInfos)
	} else {
		ordered = refs
	}

	targets := make([]TargetSpec, 0, len(ordered))
	var warnings []string
	for _, ref := range ordered {
		td, err := si.DescribeTable(ctx, ref.Database, ref.Schema, ref.Name)
		if err != nil {
			failed := ref
			return TableSuggestion{}, &failed, err
		}
		if !hasGraph {
			// Without schema_graph, FK columns get no default foreign_key rule (ADR 0025).
			td.ForeignKeys = nil
		}
		rules, tw := SuggestTableRules(td, extraFKsByTable[ref.Key()], selected, referencedColsByTable[ref.Key()], rows, now)
		warnings = append(warnings, tw...)
		targets = append(targets, TargetSpec{
			Target: ref,
			Rows:   rows,
			Rules:  rules,
		})
	}
	return TableSuggestion{
		Targets:  targets,
		Cycles:   cycles,
		Warnings: warnings,
	}, nil, nil
}

func collectGraphRelations(
	ctx context.Context,
	rl engine.RelationLister,
	refs []TargetRef,
	selected map[string]bool,
) ([]TableRelationInfo, map[string][]engine.ForeignKeyDef, map[string]map[string]bool, error) {
	type scope struct{ db, schema string }
	seenScope := map[scope]bool{}
	var relInfos []TableRelationInfo
	extraFKs := map[string][]engine.ForeignKeyDef{}
	refCols := map[string]map[string]bool{}

	for _, ref := range refs {
		sc := scope{db: ref.Database, schema: ref.Schema}
		if seenScope[sc] {
			continue
		}
		seenScope[sc] = true

		keyed, err := rl.ListKeyedColumns(ctx, sc.db, sc.schema)
		if err != nil {
			return nil, nil, nil, fmt.Errorf("list keyed columns: %w", err)
		}
		nullableCol := make(map[string]bool, len(keyed))
		for _, kc := range keyed {
			nullableCol[strings.ToLower(kc.Table)+"."+strings.ToLower(kc.Name)] = kc.Nullable
		}

		rels, err := rl.ListRelations(ctx, sc.db, sc.schema)
		if err != nil {
			return nil, nil, nil, fmt.Errorf("list relations: %w", err)
		}
		for _, tr := range rels {
			child := TargetRef{Database: sc.db, Schema: sc.schema, Name: tr.Table}
			if !selected[child.Key()] {
				continue
			}
			extraFKs[child.Key()] = append(extraFKs[child.Key()], tr.ForeignKeyDef)
			parentSchema := tr.ReferencedSchema
			if parentSchema == "" {
				parentSchema = sc.schema
			}
			parent := TargetRef{Database: sc.db, Schema: parentSchema, Name: tr.ReferencedTable}

			allNullable := len(tr.Columns) > 0
			for _, col := range tr.Columns {
				if !nullableCol[strings.ToLower(tr.Table)+"."+strings.ToLower(col)] {
					allNullable = false
					break
				}
			}
			relInfos = append(relInfos, TableRelationInfo{
				Child:    child,
				Parent:   parent,
				FK:       tr.ForeignKeyDef,
				Nullable: allNullable,
			})
			if selected[parent.Key()] {
				cols := refCols[parent.Key()]
				if cols == nil {
					cols = map[string]bool{}
					refCols[parent.Key()] = cols
				}
				for _, rc := range tr.ReferencedColumns {
					cols[strings.ToLower(rc)] = true
				}
			}
		}
	}
	return relInfos, extraFKs, refCols, nil
}
