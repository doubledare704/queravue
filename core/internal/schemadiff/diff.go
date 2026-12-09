package schemadiff

import (
	"fmt"
	"slices"
	"sort"
	"strconv"
	"strings"

	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Result is what Diff found. Changes turn the target into the source and are
// in the order ADR 0034 §3 gives: foreign key drops, other drops, alters,
// creates, foreign key adds.
type Result struct {
	Changes     []*pb.SchemaChangeItem
	NotMigrated []string
	Unsupported map[string]uint64
}

// CountByRisk counts changes per risk name (SAFE, DESTRUCTIVE, LOSSY, UNSUPPORTED).
func (r *Result) CountByRisk() map[string]uint64 {
	out := map[string]uint64{}
	for _, c := range r.Changes {
		out[riskName(c.Risk)]++
	}
	return out
}

func riskName(r pb.ChangeRisk) string {
	return strings.TrimPrefix(r.String(), "CHANGE_RISK_")
}

type phase int

const (
	phaseDropForeignKey phase = iota
	phaseDropConstraint
	phaseDropColumn
	phaseDropTable
	phaseAlterColumn
	phaseCreateTable
	phaseAddColumn
	phaseAddConstraint
	phaseAddForeignKey
	phaseUnsupported
)

type entry struct {
	item  *pb.SchemaChangeItem
	phase phase
}

type differ struct {
	f      Family
	source *Snapshot
	target *Snapshot
	out    []entry
	byID   map[string]*pb.SchemaChangeItem
	// dropIDs maps "table/column" to ids of dropped constraints and indexes that use the column.
	dropIDs      map[string][]string
	addedColumns map[string]string
	created      map[string]string
	droppedFKs   map[string]string
	droppedTable map[string]string
	// addedKeys maps "table/columns" to the id of an added unique constraint or unique index.
	addedKeys map[string]string
}

// Diff lists the changes that make target equal to source. Both must come from
// Read of the same family; other pairs yield one UNSUPPORTED change.
func Diff(source, target *Snapshot) *Result {
	if source.Family != target.Family {
		reason := fmt.Sprintf("schemas of different families (%s and %s) cannot be compared", source.Family, target.Family)
		return &Result{Changes: []*pb.SchemaChangeItem{{
			Id: "unsupported:families", Risk: pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED, Reason: reason,
		}}}
	}
	d := &differ{
		f: source.Family, source: source, target: target, byID: map[string]*pb.SchemaChangeItem{},
		dropIDs: map[string][]string{}, addedColumns: map[string]string{}, created: map[string]string{},
		droppedFKs: map[string]string{}, droppedTable: map[string]string{}, addedKeys: map[string]string{},
	}
	if source.Family == Mongo {
		d.diffMongo()
	} else {
		d.diffTables()
		d.linkTableDrops()
		d.markViewBreaks()
	}
	return &Result{Changes: d.ordered(), NotMigrated: d.notMigrated(), Unsupported: d.unsupported()}
}

func (d *differ) add(p phase, id string, table string, change *pb.SchemaChange, risk pb.ChangeRisk, reason string, deps ...string) *pb.SchemaChangeItem {
	item := &pb.SchemaChangeItem{
		Id: id, Change: change, Risk: risk, Reason: reason,
		Table: &pb.TableRef{Database: d.target.Database, Schema: d.target.Schema, Table: table},
	}
	for _, dep := range deps {
		item.DependsOn = appendDependency(item.DependsOn, dep)
	}
	d.out = append(d.out, entry{item, p})
	d.byID[id] = item
	return item
}

func appendDependency(deps []string, id string) []string {
	if id == "" || slices.Contains(deps, id) {
		return deps
	}
	return append(deps, id)
}

func (d *differ) ordered() []*pb.SchemaChangeItem {
	sort.SliceStable(d.out, func(i, j int) bool {
		a, b := d.out[i], d.out[j]
		if a.phase != b.phase {
			return a.phase < b.phase
		}
		if ta, tb := a.item.Table.GetTable(), b.item.Table.GetTable(); ta != tb {
			return ta < tb
		}
		return a.item.Id < b.item.Id
	})
	items := make([]*pb.SchemaChangeItem, len(d.out))
	for i, e := range d.out {
		items[i] = e.item
	}
	return items
}

func (d *differ) diffTables() {
	src := indexTables(d.f, d.source.Tables)
	tgt := indexTables(d.f, d.target.Tables)
	for _, s := range d.source.Tables {
		if _, ok := tgt[d.f.matchKey(s.Name)]; !ok {
			d.createTable(s)
		}
	}
	for _, t := range d.target.Tables {
		if _, ok := src[d.f.matchKey(t.Name)]; !ok {
			id := "drop_table:" + t.Name
			d.droppedTable[d.f.matchKey(t.Name)] = id
			d.add(phaseDropTable, id, t.Name, &pb.SchemaChange{Change: &pb.SchemaChange_DropTable{DropTable: &pb.DropTable{}}},
				pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE, "drops the table and its rows")
		}
	}
	for _, s := range d.source.Tables {
		if t, ok := tgt[d.f.matchKey(s.Name)]; ok {
			d.dropConstraints(withName(s, t.Name), *t)
		}
	}
	for _, s := range d.source.Tables {
		if t, ok := tgt[d.f.matchKey(s.Name)]; ok {
			d.diffTable(withName(s, t.Name), *t)
		}
	}
	for _, s := range d.source.Tables {
		if t, ok := tgt[d.f.matchKey(s.Name)]; ok {
			d.addForeignKeys(withName(s, t.Name), t)
		} else if d.f != SQLite {
			d.addForeignKeys(s, nil)
		}
	}
	if d.f == SQLite {
		d.linkInlineForeignKeys()
	}
}

// linkInlineForeignKeys makes a created SQLite table depend on the created tables its inline foreign keys reference.
func (d *differ) linkInlineForeignKeys() {
	for _, s := range d.source.Tables {
		id := d.created[d.f.matchKey(s.Name)]
		if id == "" {
			continue
		}
		for _, fk := range s.ForeignKeys {
			if ref := d.created[d.f.matchKey(fk.ReferencedTable)]; ref != id {
				d.byID[id].DependsOn = appendDependency(d.byID[id].DependsOn, ref)
			}
		}
	}
}

// withName names s as the target does: changes edit the target's table.
func withName(s Table, name string) Table {
	s.Name = name
	return s
}

func indexTables(f Family, tables []Table) map[string]*Table {
	m := make(map[string]*Table, len(tables))
	for i := range tables {
		m[f.matchKey(tables[i].Name)] = &tables[i]
	}
	return m
}

func (d *differ) createTable(t Table) {
	id := "create_table:" + t.Name
	d.created[d.f.matchKey(t.Name)] = id
	design := tableDesign(t)
	if d.f == SQLite {
		for _, fk := range t.ForeignKeys {
			design.ForeignKeys = append(design.ForeignKeys, foreignKeySpec(d.target.Schema, fk))
		}
	}
	d.add(phaseCreateTable, id, t.Name, &pb.SchemaChange{Change: &pb.SchemaChange_CreateTable{
		CreateTable: &pb.CreateTable{Design: design},
	}}, pb.ChangeRisk_CHANGE_RISK_SAFE, "")
}

func (d *differ) diffTable(s, t Table) {
	d.diffColumns(s, t)
	d.diffPrimaryKey(s, t)
	d.addConstraints(s, t)
}

func (d *differ) diffPrimaryKey(s, t Table) {
	if d.f.matchKeys(s.primaryKey()) == d.f.matchKeys(t.primaryKey()) {
		return
	}
	d.add(phaseUnsupported, "alter_primary_key:"+s.Name, s.Name, nil, pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED,
		"primary key changes are not migrated")
}

func (d *differ) notMigrated() []string {
	src := map[string]string{}
	for _, v := range d.source.Views {
		src[d.f.matchKey(v)] = v
	}
	tgt := map[string]string{}
	for _, v := range d.target.Views {
		tgt[d.f.matchKey(v)] = v
	}
	var out []string
	for k, v := range src {
		if _, ok := tgt[k]; !ok {
			out = append(out, "view "+v+" (source only)")
		}
	}
	for k, v := range tgt {
		if _, ok := src[k]; !ok {
			out = append(out, "view "+v+" (target only)")
		}
	}
	sort.Strings(out)
	return out
}

func (d *differ) unsupported() map[string]uint64 {
	out := map[string]uint64{}
	for _, side := range []map[string]uint64{d.source.Unsupported, d.target.Unsupported} {
		for k, n := range side {
			out[k] = max(out[k], n)
		}
	}
	return out
}

// changeID names a change by its kind and object path; a component with a dot or quote is quoted so two paths never share an id.
func changeID(kind string, parts ...string) string {
	quoted := make([]string, len(parts))
	for i, p := range parts {
		quoted[i] = p
		if strings.ContainsAny(p, `."\`) {
			quoted[i] = strconv.Quote(p)
		}
	}
	return kind + ":" + strings.Join(quoted, ".")
}
