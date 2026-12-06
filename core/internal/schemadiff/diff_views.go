package schemadiff

import (
	"fmt"
	"sort"
	"strings"

	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// linkTableDrops makes a dropped table wait for the drop of every foreign key
// (or referencing table) of the target that points at it.
func (d *differ) linkTableDrops() {
	for _, y := range d.target.Tables {
		for _, fk := range y.ForeignKeys {
			if fk.ReferencedSchema != "" {
				continue
			}
			refKey := d.f.matchKey(fk.ReferencedTable)
			dropID, dropped := d.droppedTable[refKey]
			if !dropped || refKey == d.f.matchKey(y.Name) {
				continue
			}
			wait := d.droppedFKs[d.f.matchKey(y.Name)+"/"+d.f.matchKey(fk.Name)]
			if own, ok := d.droppedTable[d.f.matchKey(y.Name)]; ok {
				wait = own
			}
			if wait != "" {
				d.byID[dropID].DependsOn = append(d.byID[dropID].DependsOn, wait)
			}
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
		for _, dep := range byTable[d.f.matchKey(item.Table.Table)] {
			if whole || (dep.Column != "" && d.f.matchKey(dep.Column) == d.f.matchKey(column)) {
				breaks[dep.View] = true
				guessed = guessed || dep.BestEffort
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
