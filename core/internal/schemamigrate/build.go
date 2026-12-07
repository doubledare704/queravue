package schemamigrate

import (
	"errors"
	"fmt"
	"slices"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

// Source supplies what the DDL builder needs besides the changes.
type Source struct {
	Convert func(*pb.SchemaChange) (sqldialect.Change, error)
	// Current describes an existing target table; nil when unknown.
	Current func(table string) *engine.TableDetails
}

// Build orders the selected changes into one script for the dialect.
func Build(d sqldialect.Dialect, sel *Selection, src Source) (sqldialect.Script, error) {
	steps := make([]sqldialect.MigrationStep, 0, len(sel.Changes))
	for _, it := range sel.Changes {
		ch, err := src.Convert(it.Change)
		if err != nil {
			return sqldialect.Script{}, invalid("%s: %v", it.Id, err)
		}
		step := sqldialect.MigrationStep{Target: sqldialect.Target{Schema: it.Table.GetSchema(), Table: it.Table.GetTable()}, Change: ch}
		if _, creating := ch.(sqldialect.CreateTable); !creating {
			step.Current = src.Current(it.Table.GetTable())
		}
		steps = append(steps, step)
	}
	script, err := sqldialect.BuildMigrationDDL(d, steps)
	if err != nil {
		var u *sqldialect.UnsupportedError
		if errors.As(err, &u) {
			return sqldialect.Script{}, &Error{Kind: pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED, Message: u.Reason}
		}
		return sqldialect.Script{}, invalid("%v", err)
	}
	return script, nil
}

// Review applies the confirmation rules to a built migration; nil means it may run.
func Review(sel *Selection, script sqldialect.Script, production, confirmed bool, acknowledged []string) error {
	inSelection := map[string]*pb.SchemaChangeItem{}
	for _, it := range sel.Changes {
		inSelection[it.Id] = it
	}
	for _, id := range acknowledged {
		if inSelection[id] == nil {
			return invalid("acknowledged change %q is not part of the migration", id)
		}
	}
	for _, it := range sel.Changes {
		if len(it.BreaksViews) > 0 && !slices.Contains(acknowledged, it.Id) {
			return confirmation(fmt.Sprintf("%s may break views: %s", it.Id, strings.Join(it.BreaksViews, ", ")),
				"acknowledge this change to apply it; the views are not recreated")
		}
	}
	if confirmed {
		return nil
	}
	if reasons := riskyChanges(sel, script); len(reasons) > 0 {
		return confirmation("these changes can remove data or structure: "+strings.Join(reasons, ", "), "confirm to apply")
	}
	if production {
		return confirmation("the target connection is flagged as production", "confirm to change its schema")
	}
	return nil
}

func riskyChanges(sel *Selection, script sqldialect.Script) []string {
	var out []string
	for _, it := range sel.Changes {
		if it.Risk == pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE || it.Risk == pb.ChangeRisk_CHANGE_RISK_LOSSY {
			out = append(out, it.Id)
		}
	}
	if len(out) == 0 {
		for _, st := range script.Statements {
			if st.Destructive {
				out = append(out, st.Summary)
			}
		}
	}
	if len(out) > 3 {
		out = append(out[:3], fmt.Sprintf("and %d more", len(out)-3))
	}
	return out
}

func confirmation(msg, hint string) *Error {
	return &Error{Kind: pb.CompareErrorKind_COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED, Message: msg, Hint: hint}
}
