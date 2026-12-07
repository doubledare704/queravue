package schemadiff

import (
	"fmt"
	"sort"
	"strings"

	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// linkTableDrops makes a dropped table wait for the drop of every foreign key
// that points at it. Keys between two dropped tables get their own drop, so
// mutually referencing tables never wait for each other.
func (d *differ) linkTableDrops() {
	for _, y := range d.target.Tables {
		_, yDropped := d.droppedTable[d.f.matchKey(y.Name)]
		for _, fk := range y.ForeignKeys {
			refKey := d.f.matchKey(fk.ReferencedTable)
			dropID, dropped := d.droppedTable[refKey]
			if fk.ReferencedSchema != "" || !dropped || refKey == d.f.matchKey(y.Name) {
				continue
			}
			fkKey := d.f.matchKey(y.Name) + "/" + d.f.matchKey(fk.Name)
			if _, known := d.droppedFKs[fkKey]; !known && yDropped && d.f != SQLite {
				id := changeID("drop_foreign_key", y.Name, fk.Name)
				d.droppedFKs[fkKey] = id
				d.add(phaseDropForeignKey, id, y.Name, dropConstraint(fk.Name), pb.ChangeRisk_CHANGE_RISK_DESTRUCTIVE, "")
			}
			d.byID[dropID].DependsOn = appendDependency(d.byID[dropID].DependsOn, d.droppedFKs[fkKey])
		}
	}
}

// markViewBreaks names the target views that read what a change drops or retypes.
func (d *differ) markViewBreaks() {
	byTable := map[string][]ViewDependency{}
	for _, dep := range d.target.ViewDeps {
		k := d.f.matchKey(dep.Table)
		byTable[k] = append(byTable[k], dep)
	}
	if len(byTable) == 0 {
		return
	}
	for _, e := range d.out {
		item := e.item
		column, whole, ok := breakingTarget(item.GetChange())
		if !ok {
			continue
		}
		breaks := map[string]bool{}
		guessed := false
		deps := byTable[d.f.matchKey(item.Table.Table)]
		withColumns := map[string]bool{}
		for _, dep := range deps {
			withColumns[dep.View] = withColumns[dep.View] || dep.Column != ""
		}
		for _, dep := range deps {
			columnMatch := dep.Column != "" && d.f.matchKey(dep.Column) == d.f.matchKey(column)
			tableOnly := dep.Column == "" && !withColumns[dep.View]
			if whole || columnMatch || tableOnly {
				breaks[dep.View] = true
				guessed = guessed || dep.BestEffort || tableOnly && !whole
			}
		}
		if len(breaks) == 0 {
			continue
		}
		for v := range breaks {
			item.BreaksViews = append(item.BreaksViews, v)
		}
		sort.Strings(item.BreaksViews)
		verb := "breaks"
		if guessed {
			verb = "may break"
		}
		item.Reason = joinReasons(item.Reason, fmt.Sprintf("%s view %s", verb, strings.Join(item.BreaksViews, ", ")))
	}
}

func breakingTarget(c *pb.SchemaChange) (column string, whole, ok bool) {
	switch v := c.GetChange().(type) {
	case *pb.SchemaChange_DropTable:
		return "", true, true
	case *pb.SchemaChange_DropColumn:
		return v.DropColumn.Name, false, true
	case *pb.SchemaChange_AlterColumn:
		a := v.AlterColumn
		return a.After.Name, false, a.Before.TypeName != a.After.TypeName
	}
	return "", false, false
}
