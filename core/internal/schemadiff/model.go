// Package schemadiff reads schema snapshots from bulk catalog queries and
// compares two snapshots of the same dialect family (ADR 0034).
package schemadiff

import (
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// Family is a group of servers that share catalog layout and DDL.
type Family string

// Families that can be read and compared.
const (
	Postgres Family = "postgres"
	MySQL    Family = "mysql"
	MSSQL    Family = "mssql"
	SQLite   Family = "sqlite"
	Mongo    Family = "mongo"
)

// Snapshot is the normalised structure of one schema.
type Snapshot struct {
	Family      Family
	Database    string
	Schema      string
	Tables      []Table
	Collections []Collection
	Views       []string
	TimeSeries  []string
	ViewDeps    []ViewDependency
	// Unsupported counts objects that are not compared, per kind.
	Unsupported map[string]uint64
}

// Collection is one MongoDB collection.
type Collection struct {
	Name       string
	Capped     bool
	Indexes    []engine.IndexSpec
	Validation engine.ValidationRule
}

// Table is one base table.
type Table struct {
	Name        string
	Columns     []engine.ColumnDef
	Indexes     []Index
	Uniques     []Unique
	Checks      []Check
	ForeignKeys []engine.ForeignKeyDef
}

// Index is a secondary index; constraint-backed indexes are not listed.
type Index struct {
	engine.IndexDef
	Method    string
	Predicate string
	// Descending has one flag per key column.
	Descending []bool
}

// Unique is a unique constraint.
type Unique struct {
	Name    string
	Columns []string
}

// Check is a check constraint.
type Check struct {
	Name       string
	Expression string
}

// ViewDependency says a view reads a table, or one column of it.
type ViewDependency struct {
	View   string
	Table  string
	Column string
	// BestEffort marks dependencies found by matching names in view text.
	BestEffort bool
}

func (t *Table) primaryKey() []string {
	var pk []engine.ColumnDef
	for _, c := range t.Columns {
		if c.PrimaryKeyOrder > 0 {
			pk = append(pk, c)
		}
	}
	for i := 1; i < len(pk); i++ {
		for j := i; j > 0 && pk[j].PrimaryKeyOrder < pk[j-1].PrimaryKeyOrder; j-- {
			pk[j], pk[j-1] = pk[j-1], pk[j]
		}
	}
	names := make([]string, len(pk))
	for i, c := range pk {
		names[i] = c.Name
	}
	return names
}

func (f Family) foldsCase() bool { return f != Postgres && f != Mongo }

// matchKey is the form of name under which two sides are matched.
func (f Family) matchKey(name string) string {
	if f.foldsCase() {
		return strings.ToLower(name)
	}
	return name
}

func (f Family) matchKeys(names []string) string {
	keys := make([]string, len(names))
	for i, n := range names {
		keys[i] = f.matchKey(n)
	}
	return strings.Join(keys, "\x00")
}
