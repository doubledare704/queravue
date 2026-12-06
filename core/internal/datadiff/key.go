package datadiff

import (
	"cmp"
	"fmt"
	"slices"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func resolveKey(requested []string, source, target Table, mapping map[string]string) ([]string, error) {
	key := requested
	if len(key) == 0 {
		key = primaryKey(source)
	}
	if len(key) == 0 || !isUniqueKey(source, key) {
		return nil, fmt.Errorf("%w: choose a primary key or a non-null unique key on the source", ErrKeyMissing)
	}
	targetKey := make([]string, len(key))
	for i, name := range key {
		targetName, ok := mapping[name]
		if !ok {
			return nil, fmt.Errorf("%w: key column %q must be mapped", ErrKeyMissing, name)
		}
		targetKey[i] = targetName
	}
	if !isUniqueKey(target, targetKey) {
		return nil, fmt.Errorf("%w: mapped columns must form a primary key or a non-null unique key on the target", ErrKeyMissing)
	}
	return slices.Clone(key), nil
}

func primaryKey(table Table) []string {
	var columns []engine.ColumnDef
	for _, col := range table.Columns {
		if col.IsPrimaryKey {
			columns = append(columns, col)
		}
	}
	slices.SortStableFunc(columns, func(a, b engine.ColumnDef) int {
		return cmp.Compare(a.PrimaryKeyOrder, b.PrimaryKeyOrder)
	})
	key := make([]string, len(columns))
	if len(key) == 0 {
		for _, index := range table.Indexes {
			if index.IsPrimary {
				return indexColumns(index)
			}
		}
	}
	for i, col := range columns {
		key[i] = col.Name
	}
	return key
}

func isUniqueKey(table Table, key []string) bool {
	sorted := slices.Clone(key)
	slices.Sort(sorted)
	if len(slices.Compact(slices.Clone(sorted))) != len(sorted) {
		return false
	}
	columns := columnsByName(table.Columns)
	for _, name := range sorted {
		if _, ok := columns[name]; !ok {
			return false
		}
	}
	primary := primaryKey(table)
	slices.Sort(primary)
	if slices.Equal(primary, sorted) {
		return true
	}
	for _, name := range sorted {
		if columns[name].Nullable {
			return false
		}
	}
	for _, index := range table.Indexes {
		if index.Spec.Unique {
			names := indexColumns(index)
			slices.Sort(names)
			if slices.Equal(names, sorted) {
				return true
			}
		}
	}
	return false
}

func indexColumns(index engine.IndexInfo) []string {
	if index.Spec.PartialPredicate != "" {
		return nil
	}
	names := make([]string, len(index.Spec.Keys))
	for i, key := range index.Spec.Keys {
		if key.IsExpression || (key.Kind != engine.IndexKeyAscending && key.Kind != engine.IndexKeyDescending) {
			return nil
		}
		names[i] = key.Name
	}
	return names
}
