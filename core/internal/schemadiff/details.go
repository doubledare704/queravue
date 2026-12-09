package schemadiff

import (
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// FamilyOf maps an engine family name to a readable Family.
func FamilyOf(name string) (Family, bool) {
	f := Family(name)
	switch f {
	case Postgres, MySQL, MSSQL, SQLite, Mongo:
		return f, true
	case "mongodb":
		return Mongo, true
	}
	return "", false
}

// TableDetails describes the table as the snapshot saw it, for the DDL builder; nil when absent.
func (s *Snapshot) TableDetails(name string) *engine.TableDetails {
	for _, t := range s.Tables {
		if !strings.EqualFold(t.Name, name) && t.Name != name {
			continue
		}
		d := &engine.TableDetails{
			Schema: s.Schema, Table: t.Name, Type: engine.ObjectTypeTable,
			Columns: t.Columns, ForeignKeys: t.ForeignKeys,
		}
		for _, ix := range t.Indexes {
			d.Indexes = append(d.Indexes, ix.IndexDef)
		}
		return d
	}
	return nil
}
