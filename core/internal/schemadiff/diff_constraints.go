package schemadiff

import (
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const sqliteConstraintReason = "SQLite cannot add or drop constraints on an existing table"

func (d *differ) constraintRisk(risk pb.ChangeRisk) (pb.ChangeRisk, string) {
	if d.f == SQLite {
		return pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, sqliteConstraintReason
	}
	return risk, ""
}

func (d *differ) foreignKeySignature(fk engine.ForeignKeyDef) string {
	return d.f.matchKeys(fk.Columns) + "->" + d.f.matchKey(fk.ReferencedSchema) + "." + d.f.matchKey(fk.ReferencedTable) +
		"(" + d.f.matchKeys(fk.ReferencedColumns) + ")"
}

func sameForeignKey(a, b engine.ForeignKeyDef, d *differ) bool {
	return d.foreignKeySignature(a) == d.foreignKeySignature(b) && a.OnDelete == b.OnDelete && a.OnUpdate == b.OnUpdate
}

func sameIndex(a, b Index, f Family) bool {
	return a.IsUnique == b.IsUnique && a.Method == b.Method && a.Predicate == b.Predicate &&
		f.matchKeys(a.Columns) == f.matchKeys(b.Columns)
}

func (d *differ) recordDrop(id, table string, columns []string) {
	for _, c := range columns {
		k := d.columnKey(table, c)
		d.dropIDs[k] = append(d.dropIDs[k], id)
	}
}

func (d *differ) dropConstraints(s, t Table) {
	srcIdx := map[string]Index{}
	for _, ix := range s.Indexes {
		srcIdx[d.f.matchKey(ix.Name)] = ix
	}
	for _, ix := range t.Indexes {
		if want, ok := srcIdx[d.f.matchKey(ix.Name)]; ok && sameIndex(want, ix, d.f) {
			continue
		}
		id := changeID("drop_index", t.Name, ix.Name)
		d.recordDrop(id, t.Name, ix.Columns)
		d.add(phaseDropConstraint, id, t.Name,
			&pb.SchemaChange{Change: &pb.SchemaChange_DropIndex{DropIndex: &pb.DropIndexChange{Name: ix.Name}}},
			pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE, "")
	}
	srcUnique := map[string]bool{}
	for _, u := range s.Uniques {
		srcUnique[d.f.matchKeys(u.Columns)] = true
	}
	for _, u := range t.Uniques {
		if srcUnique[d.f.matchKeys(u.Columns)] {
			continue
		}
		id := changeID("drop_unique", t.Name, u.Name)
		d.recordDrop(id, t.Name, u.Columns)
		risk, reason := d.constraintRisk(pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE)
		d.add(phaseDropConstraint, id, t.Name, dropConstraint(u.Name), risk, reason)
	}
	srcCheck := map[string]string{}
	for _, c := range s.Checks {
		srcCheck[d.f.matchKey(c.Name)] = c.Expression
	}
	for _, c := range t.Checks {
		if expr, ok := srcCheck[d.f.matchKey(c.Name)]; ok && expr == c.Expression {
			continue
		}
		risk, reason := d.constraintRisk(pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE)
		d.add(phaseDropConstraint, changeID("drop_check", t.Name, c.Name), t.Name, dropConstraint(c.Name), risk, reason)
	}
	srcFK := map[string]engine.ForeignKeyDef{}
	for _, fk := range s.ForeignKeys {
		srcFK[d.foreignKeySignature(fk)] = fk
	}
	for _, fk := range t.ForeignKeys {
		if want, ok := srcFK[d.foreignKeySignature(fk)]; ok && sameForeignKey(want, fk, d) {
			continue
		}
		id := changeID("drop_foreign_key", t.Name, fk.Name)
		d.droppedFKs[d.f.matchKey(t.Name)+"/"+d.f.matchKey(fk.Name)] = id
		d.recordDrop(id, t.Name, fk.Columns)
		if fk.ReferencedSchema == "" {
			d.recordDrop(id, fk.ReferencedTable, fk.ReferencedColumns)
		}
		risk, reason := d.constraintRisk(pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE)
		d.add(phaseDropForeignKey, id, t.Name, dropConstraint(fk.Name), risk, reason)
	}
}

func dropConstraint(name string) *pb.SchemaChange {
	return &pb.SchemaChange{Change: &pb.SchemaChange_DropConstraint{DropConstraint: &pb.DropConstraint{Name: name}}}
}

func (d *differ) keyOf(table string, columns []string) string {
	return d.f.matchKey(table) + "/" + d.f.matchKeys(columns)
}

func (d *differ) columnAdds(table string, columns []string) []string {
	var ids []string
	for _, c := range columns {
		ids = append(ids, d.addedColumns[d.columnKey(table, c)])
	}
	return ids
}

func (d *differ) addConstraints(s, t Table) {
	tgtIdx := map[string]Index{}
	for _, ix := range t.Indexes {
		tgtIdx[d.f.matchKey(ix.Name)] = ix
	}
	for _, ix := range s.Indexes {
		if have, ok := tgtIdx[d.f.matchKey(ix.Name)]; ok && sameIndex(ix, have, d.f) {
			continue
		}
		deps := d.columnAdds(s.Name, ix.Columns)
		if have, ok := tgtIdx[d.f.matchKey(ix.Name)]; ok {
			deps = append(deps, changeID("drop_index", t.Name, have.Name))
		}
		id := changeID("add_index", s.Name, ix.Name)
		if ix.IsUnique {
			d.addedKeys[d.keyOf(s.Name, ix.Columns)] = id
		}
		d.add(phaseAddConstraint, id, s.Name,
			&pb.SchemaChange{Change: &pb.SchemaChange_AddIndex{AddIndex: &pb.AddIndex{Index: indexSpec(ix)}}},
			pb.ChangeRisk_CHANGE_RISK_SAFE, "", deps...)
	}
	tgtUnique := map[string]bool{}
	tgtUniqueName := map[string]Unique{}
	for _, u := range t.Uniques {
		tgtUnique[d.f.matchKeys(u.Columns)] = true
		tgtUniqueName[d.f.matchKey(u.Name)] = u
	}
	for _, u := range s.Uniques {
		if tgtUnique[d.f.matchKeys(u.Columns)] {
			continue
		}
		risk, reason := d.constraintRisk(pb.ChangeRisk_CHANGE_RISK_SAFE)
		deps := d.columnAdds(s.Name, u.Columns)
		if old, ok := tgtUniqueName[d.f.matchKey(u.Name)]; ok {
			deps = append(deps, changeID("drop_unique", t.Name, old.Name))
		}
		id := changeID("add_unique", s.Name, u.Name)
		d.addedKeys[d.keyOf(s.Name, u.Columns)] = id
		d.add(phaseAddConstraint, id, s.Name,
			&pb.SchemaChange{Change: &pb.SchemaChange_AddUnique{AddUnique: &pb.AddUnique{Unique: &pb.UniqueSpec{Name: u.Name, Columns: u.Columns}}}},
			risk, reason, deps...)
	}
	tgtCheck := map[string]Check{}
	for _, c := range t.Checks {
		tgtCheck[d.f.matchKey(c.Name)] = c
	}
	for _, c := range s.Checks {
		old, ok := tgtCheck[d.f.matchKey(c.Name)]
		if ok && old.Expression == c.Expression {
			continue
		}
		risk, reason := d.constraintRisk(pb.ChangeRisk_CHANGE_RISK_SAFE)
		var deps []string
		if ok {
			deps = append(deps, changeID("drop_check", t.Name, old.Name))
		}
		d.add(phaseAddConstraint, changeID("add_check", s.Name, c.Name), s.Name,
			&pb.SchemaChange{Change: &pb.SchemaChange_AddCheck{AddCheck: &pb.AddCheck{Check: &pb.CheckSpec{Name: c.Name, Expression: c.Expression}}}},
			risk, reason, deps...)
	}
}

// addForeignKeys adds the keys of s that target t lacks; a nil t means s is new.
func (d *differ) addForeignKeys(s Table, t *Table) {
	have := map[string]engine.ForeignKeyDef{}
	if t != nil {
		for _, fk := range t.ForeignKeys {
			have[d.foreignKeySignature(fk)] = fk
		}
	}
	for _, fk := range s.ForeignKeys {
		if existing, ok := have[d.foreignKeySignature(fk)]; ok && sameForeignKey(fk, existing, d) {
			continue
		}
		deps := append(d.columnAdds(s.Name, fk.Columns), d.created[d.f.matchKey(s.Name)])
		if fk.ReferencedSchema == "" {
			deps = append(deps, d.created[d.f.matchKey(fk.ReferencedTable)])
			deps = append(deps, d.columnAdds(fk.ReferencedTable, fk.ReferencedColumns)...)
			deps = append(deps, d.addedKeys[d.keyOf(fk.ReferencedTable, fk.ReferencedColumns)])
		}
		deps = append(deps, d.droppedFKs[d.f.matchKey(s.Name)+"/"+d.f.matchKey(fk.Name)])
		risk, reason := pb.ChangeRisk_CHANGE_RISK_SAFE, ""
		if t != nil {
			risk, reason = d.constraintRisk(risk)
		}
		d.add(phaseAddForeignKey, changeID("add_foreign_key", s.Name, fk.Name), s.Name,
			&pb.SchemaChange{Change: &pb.SchemaChange_AddForeignKey{AddForeignKey: &pb.AddForeignKey{ForeignKey: foreignKeySpec(d.target.Schema, fk)}}},
			risk, reason, deps...)
	}
}

func joinReasons(a, b string) string {
	if a == "" {
		return b
	}
	return strings.Join([]string{a, b}, "; ")
}
