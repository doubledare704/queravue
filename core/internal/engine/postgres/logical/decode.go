package logical

import (
	"fmt"
	"slices"

	"github.com/jackc/pglogrepl"
	"github.com/jackc/pgx/v5/pgtype"

	"github.com/doubledare704/queravue/core/internal/changesource"
)

type relationColumn struct {
	Name     string
	DataType uint32
	Flags    uint8
}

type relationInfo struct {
	ID      uint32
	Table   changesource.Table
	Columns []relationColumn
}

func relationFromMsg(m *pglogrepl.RelationMessage) *relationInfo {
	cols := make([]relationColumn, len(m.Columns))
	for i, c := range m.Columns {
		cols[i] = relationColumn{
			Name:     c.Name,
			DataType: c.DataType,
			Flags:    c.Flags,
		}
	}
	return &relationInfo{
		ID:      m.RelationID,
		Table:   normTable(changesource.Table{Schema: m.Namespace, Name: m.RelationName}),
		Columns: cols,
	}
}

func validateRelation(cur, prev *relationInfo, expectedCols []string) error {
	if prev != nil {
		if len(cur.Columns) != len(prev.Columns) {
			return fmt.Errorf("%w: %s.%s column count changed (%d -> %d)",
				changesource.ErrSchemaDrift, cur.Table.Schema, cur.Table.Name, len(prev.Columns), len(cur.Columns))
		}
		for i, c := range cur.Columns {
			if c.Name != prev.Columns[i].Name || c.DataType != prev.Columns[i].DataType {
				return fmt.Errorf("%w: %s.%s column %q changed",
					changesource.ErrSchemaDrift, cur.Table.Schema, cur.Table.Name, c.Name)
			}
		}
	}
	if len(expectedCols) > 0 {
		names := make([]string, len(cur.Columns))
		for i, c := range cur.Columns {
			names[i] = c.Name
		}
		if !slices.Equal(names, expectedCols) {
			return fmt.Errorf("%w: %s.%s columns no longer match sync mapping",
				changesource.ErrSchemaDrift, cur.Table.Schema, cur.Table.Name)
		}
	}
	return nil
}

type decoder struct {
	typeMap *pgtype.Map
}

func newDecoder() *decoder {
	return &decoder{typeMap: pgtype.NewMap()}
}

func (d *decoder) decodeTuple(rel *relationInfo, t *pglogrepl.TupleData) (map[string]any, []string, error) {
	if t == nil {
		return nil, nil, nil
	}
	row := make(map[string]any, len(t.Columns))
	var unchanged []string
	for i, col := range t.Columns {
		if i >= len(rel.Columns) {
			break
		}
		meta := rel.Columns[i]
		switch col.DataType {
		case pglogrepl.TupleDataTypeNull:
			row[meta.Name] = nil
		case pglogrepl.TupleDataTypeToast:
			unchanged = append(unchanged, meta.Name)
		case pglogrepl.TupleDataTypeText:
			val, err := d.decodeText(meta.DataType, col.Data)
			if err != nil {
				return nil, nil, err
			}
			row[meta.Name] = val
		}
	}
	return row, unchanged, nil
}

func (d *decoder) decodeText(oid uint32, data []byte) (any, error) {
	if dt, ok := d.typeMap.TypeForOID(oid); ok {
		v, err := dt.Codec.DecodeValue(d.typeMap, oid, pgtype.TextFormatCode, data)
		if err == nil {
			return v, nil
		}
	}
	return string(data), nil
}

func extractKey(rel *relationInfo, row map[string]any, configuredKeys []string) (map[string]any, error) {
	if len(configuredKeys) > 0 {
		key := make(map[string]any, len(configuredKeys))
		for _, k := range configuredKeys {
			v, ok := row[k]
			if !ok {
				return nil, fmt.Errorf("postgres: missing key column %q in tuple for %s.%s", k, rel.Table.Schema, rel.Table.Name)
			}
			key[k] = v
		}
		return key, nil
	}
	key := make(map[string]any)
	for _, col := range rel.Columns {
		if col.Flags&1 != 0 {
			if v, ok := row[col.Name]; ok {
				key[col.Name] = v
			}
		}
	}
	if len(key) == 0 {
		return nil, fmt.Errorf("postgres: no key columns in tuple for %s.%s", rel.Table.Schema, rel.Table.Name)
	}
	return key, nil
}

func (d *decoder) decodeInsert(rel *relationInfo, m *pglogrepl.InsertMessage, configuredKeys []string) (changesource.Change, error) {
	row, unchanged, err := d.decodeTuple(rel, m.Tuple)
	if err != nil {
		return changesource.Change{}, err
	}
	key, err := extractKey(rel, row, configuredKeys)
	if err != nil {
		return changesource.Change{}, err
	}
	return changesource.Change{
		Op:               changesource.OpInsert,
		Table:            rel.Table,
		Key:              key,
		Row:              row,
		UnchangedColumns: unchanged,
	}, nil
}

func (d *decoder) decodeUpdate(rel *relationInfo, m *pglogrepl.UpdateMessage, configuredKeys []string) (changesource.Change, error) {
	newRow, unchanged, err := d.decodeTuple(rel, m.NewTuple)
	if err != nil {
		return changesource.Change{}, err
	}
	var key map[string]any
	if m.OldTuple != nil {
		oldRow, _, err := d.decodeTuple(rel, m.OldTuple)
		if err != nil {
			return changesource.Change{}, err
		}
		key, err = extractKey(rel, oldRow, configuredKeys)
		if err != nil {
			return changesource.Change{}, err
		}
	}
	if len(key) == 0 {
		key, err = extractKey(rel, newRow, configuredKeys)
		if err != nil {
			return changesource.Change{}, err
		}
	}
	return changesource.Change{
		Op:               changesource.OpUpdate,
		Table:            rel.Table,
		Key:              key,
		Row:              newRow,
		UnchangedColumns: unchanged,
	}, nil
}

func (d *decoder) decodeDelete(rel *relationInfo, m *pglogrepl.DeleteMessage, configuredKeys []string) (changesource.Change, error) {
	oldRow, _, err := d.decodeTuple(rel, m.OldTuple)
	if err != nil {
		return changesource.Change{}, err
	}
	key, err := extractKey(rel, oldRow, configuredKeys)
	if err != nil {
		return changesource.Change{}, err
	}
	return changesource.Change{
		Op:    changesource.OpDelete,
		Table: rel.Table,
		Key:   key,
	}, nil
}
