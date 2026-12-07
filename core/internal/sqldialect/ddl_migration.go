package sqldialect

import (
	"errors"
	"fmt"
	"slices"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// MigrationStep is one change in a migration; steps arrive in run order.
type MigrationStep struct {
	Target  Target
	Current *engine.TableDetails
	Change  Change
}

// BuildMigrationDDL turns ordered steps of many tables into one script. Dialects that rebuild
// tables for alters get one entry per table (as the diagram builder does); the others keep the
// given order so drops run before creates across tables.
func BuildMigrationDDL(d Dialect, steps []MigrationStep) (Script, error) {
	if len(steps) == 0 {
		return Script{}, errors.New("no changes to apply")
	}
	if ddlProfileFor(d).rebuildForAlter || d.ID() == "duckdb" {
		return BuildDiagramDDL(d, groupByTable(steps))
	}
	out := Script{Transactional: true}
	for i := 0; i < len(steps); {
		j := i + 1
		for j < len(steps) && steps[j].Target == steps[i].Target {
			j++
		}
		changes := make([]Change, 0, j-i)
		for _, s := range steps[i:j] {
			changes = append(changes, s.Change)
		}
		script, err := BuildDDL(d, steps[i].Target, steps[i].Current, changes)
		if err != nil {
			var u *UnsupportedError
			if errors.As(err, &u) {
				return Script{}, &UnsupportedError{Reason: steps[i].Target.Table + ": " + u.Reason}
			}
			return Script{}, fmt.Errorf("%s: %w", steps[i].Target.Table, err)
		}
		out.Statements = append(out.Statements, script.Statements...)
		for _, w := range script.Warnings {
			if !slices.Contains(out.Warnings, w) {
				out.Warnings = append(out.Warnings, w)
			}
		}
		out.Transactional = out.Transactional && script.Transactional
		i = j
	}
	return out, nil
}

func groupByTable(steps []MigrationStep) []TableChanges {
	var tables []TableChanges
	index := map[Target]int{}
	for _, s := range steps {
		i, ok := index[s.Target]
		if !ok {
			i = len(tables)
			index[s.Target] = i
			tables = append(tables, TableChanges{Target: s.Target, Current: s.Current})
		}
		tables[i].Changes = append(tables[i].Changes, s.Change)
	}
	return tables
}
