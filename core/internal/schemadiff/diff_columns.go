package schemadiff

import (
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func (d *differ) columnKey(table, column string) string {
	return d.f.matchKey(table) + "/" + d.f.matchKey(column)
}

func (d *differ) diffColumns(s, t Table) {
	src := make(map[string]engine.ColumnDef, len(s.Columns))
	for _, c := range s.Columns {
		src[d.f.matchKey(c.Name)] = c
	}
	tgt := make(map[string]engine.ColumnDef, len(t.Columns))
	for _, c := range t.Columns {
		tgt[d.f.matchKey(c.Name)] = c
	}
	addedAt := map[int]*pb.SchemaChangeItem{}
	for i, c := range s.Columns {
		before, ok := tgt[d.f.matchKey(c.Name)]
		if !ok {
			addedAt[i] = d.addColumn(s.Name, c)
			continue
		}
		d.alterColumn(s.Name, before, c)
	}
	for i, c := range t.Columns {
		if _, ok := src[d.f.matchKey(c.Name)]; !ok {
			dropped := d.add(phaseDropColumn, changeID("drop_column", t.Name, c.Name), t.Name,
				&pb.SchemaChange{Change: &pb.SchemaChange_DropColumn{DropColumn: &pb.DropColumn{Name: c.Name}}},
				pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE, "drops the column and its values", d.dropIDs[d.columnKey(t.Name, c.Name)]...)
			markPossibleRename(dropped, c, addedAt[i])
		}
	}
}

// markPossibleRename pairs a dropped column with the column added at the same position when both have the same type.
func markPossibleRename(dropped *pb.SchemaChangeItem, droppedColumn engine.ColumnDef, added *pb.SchemaChangeItem) {
	if added == nil || !strings.EqualFold(droppedColumn.TypeName, added.GetChange().GetAddColumn().GetColumn().GetTypeName()) {
		return
	}
	dropped.PossibleRenameWith = added.Id
	added.PossibleRenameWith = dropped.Id
}

func (d *differ) addColumn(table string, c engine.ColumnDef) *pb.SchemaChangeItem {
	risk, reason := pb.ChangeRisk_CHANGE_RISK_SAFE, ""
	if !c.Nullable && c.DefaultValue == nil && !c.Identity {
		risk, reason = pb.ChangeRisk_CHANGE_RISK_LOSSY, "NOT NULL without a default fails on a table that has rows"
	}
	id := changeID("add_column", table, c.Name)
	d.addedColumns[d.columnKey(table, c.Name)] = id
	return d.add(phaseAddColumn, id, table,
		&pb.SchemaChange{Change: &pb.SchemaChange_AddColumn{AddColumn: &pb.AddColumn{Column: columnSpec(c)}}}, risk, reason)
}

func (d *differ) alterColumn(table string, before, after engine.ColumnDef) {
	var reasons []string
	risk := pb.ChangeRisk_CHANGE_RISK_SAFE
	raise := func(r pb.ChangeRisk, why string) {
		if r == pb.ChangeRisk_CHANGE_RISK_SAFE {
			return
		}
		reasons = append(reasons, why)
		if riskRank(r) > riskRank(risk) {
			risk = r
		}
	}
	changed := false
	if before.TypeName != after.TypeName {
		changed = true
		raise(typeChange(d.f, before.TypeName, after.TypeName))
	}
	if before.Nullable != after.Nullable {
		changed = true
		if before.Nullable {
			raise(pb.ChangeRisk_CHANGE_RISK_LOSSY, "NOT NULL fails when the column holds NULL")
		}
	}
	if before.Identity != after.Identity {
		changed = true
		raise(pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, "identity changes are not migrated")
	}
	if !equalOptional(before.DefaultValue, after.DefaultValue, false) || !equalOptional(before.Collation, after.Collation, true) {
		changed = true
	}
	if !changed {
		return
	}
	d.add(phaseAlterColumn, changeID("alter_column", table, after.Name), table, &pb.SchemaChange{Change: &pb.SchemaChange_AlterColumn{
		AlterColumn: &pb.AlterColumn{Before: columnSpec(before), After: columnSpec(after)},
	}}, risk, strings.Join(reasons, "; "))
}

func riskRank(r pb.ChangeRisk) int {
	switch r {
	case pb.ChangeRisk_CHANGE_RISK_LOSSY:
		return 2
	case pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED:
		return 3
	case pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE:
		return 4
	}
	return 1
}

func equalOptional(a, b *string, fold bool) bool {
	if a == nil || b == nil {
		return a == b
	}
	if fold {
		return strings.EqualFold(*a, *b)
	}
	return *a == *b
}
