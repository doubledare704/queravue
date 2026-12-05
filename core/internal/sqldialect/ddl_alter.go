package sqldialect

import (
	"errors"
	"fmt"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// Handles SQLite column alters and foreign keys on existing columns via table
// rebuild; only added columns may accompany them (ADR 0014).
func (b *ddlBuilder) rebuildIfNeeded(changes []Change) error {
	if !b.p.rebuildForAlter {
		return nil
	}
	var parts rebuildParts
	others := 0
	for _, ch := range changes {
		switch c := ch.(type) {
		case AlterColumn:
			parts.alters = append(parts.alters, c)
		case AddForeignKey:
			parts.foreignKeys = append(parts.foreignKeys, c.ForeignKey)
		case AddColumn:
			parts.added = append(parts.added, c.Column)
		case referencingColumn:
			parts.added = append(parts.added, c.Column)
			parts.foreignKeys = append(parts.foreignKeys, c.ForeignKey)
		default:
			others++
		}
	}
	if len(parts.alters) == 0 && !hasTableLevelForeignKey(changes) {
		return nil
	}
	if others > 0 {
		return &UnsupportedError{Reason: "SQLite rebuilds the table to alter a column or add a foreign key to an existing column, so only added columns can go with it: apply those changes on their own, then the rest"}
	}
	if err := b.rebuildSQLite(parts); err != nil {
		var u *UnsupportedError
		if errors.As(err, &u) {
			return err
		}
		return fmt.Errorf("alter column: %w", err)
	}
	b.rebuilt = true
	return nil
}

func (b *ddlBuilder) addColumn(col ColumnSpec) error {
	def, err := b.columnDefinition(col)
	if err != nil {
		return err
	}
	b.emit("ALTER TABLE "+b.table()+b.p.addColKeyword()+def, "Add column "+col.Name, false)
	return nil
}

func (b *ddlBuilder) renameTable(newName string) error {
	if newName == "" {
		return errors.New("a new table name is required")
	}
	if b.p.renameViaSpRename {
		old := b.q(b.target.Table)
		if b.target.Schema != "" {
			old = b.q(b.target.Schema) + "." + old
		}
		b.emit("EXEC sp_rename N"+quoteString(old)+", N"+quoteString(newName), "Rename table "+b.target.Table+" to "+newName, false)
		b.warn("sp_rename does not update views, procedures or scripts that use the old table name.")
	} else {
		b.emit("ALTER TABLE "+b.table()+" RENAME TO "+b.q(newName), "Rename table "+b.target.Table+" to "+newName, false)
	}
	b.target.Table = newName
	return nil
}

func (b *ddlBuilder) renameColumn(from, to string) {
	summary := "Rename column " + from + " to " + to
	if b.p.renameViaSpRename {
		path := b.q(b.target.Table) + "." + b.q(from)
		if b.target.Schema != "" {
			path = b.q(b.target.Schema) + "." + path
		}
		b.emit("EXEC sp_rename N"+quoteString(path)+", N"+quoteString(to)+", N'COLUMN'", summary, false)
		return
	}
	b.emit("ALTER TABLE "+b.table()+" RENAME COLUMN "+b.q(from)+" TO "+b.q(to), summary, false)
}

func sameType(a, b string) bool {
	return strings.EqualFold(strings.Join(strings.Fields(a), " "), strings.Join(strings.Fields(b), " "))
}

func sameOptional(a, b *string) bool {
	if a == nil || b == nil {
		return a == b
	}
	return *a == *b
}

func (b *ddlBuilder) alterColumn(before, after ColumnSpec) error {
	typeChanged := !sameType(before.TypeName, after.TypeName)
	nullChanged := before.Nullable != after.Nullable
	defaultChanged := !sameOptional(before.Default, after.Default)
	collationChanged := !sameOptional(before.Collation, after.Collation)
	identityChanged := before.Identity != after.Identity
	if !typeChanged && !nullChanged && !defaultChanged && !collationChanged && !identityChanged {
		return errors.New("alter column " + after.Name + ": nothing differs")
	}
	summary := "Alter column " + after.Name
	table := "ALTER TABLE " + b.table()
	col := b.q(after.Name)

	switch b.p.alterColumn {
	case alterColumnSubclauses:
		if identityChanged {
			return unsupported("changing whether a column is auto-generated is not supported on this server")
		}
		if typeChanged || collationChanged {
			collation, err := b.collation(after)
			if err != nil {
				return err
			}
			b.emit(table+" ALTER COLUMN "+col+" TYPE "+after.TypeName+collation, summary+" type", typeChanged)
		}
		if nullChanged {
			verb := "DROP"
			if !after.Nullable {
				verb = "SET"
			}
			b.emit(table+" ALTER COLUMN "+col+" "+verb+" NOT NULL", summary+" nullability", false)
		}
		if defaultChanged {
			action := "DROP DEFAULT"
			if after.Default != nil {
				action = "SET DEFAULT " + *after.Default
			}
			b.emit(table+" ALTER COLUMN "+col+" "+action, summary+" default", false)
		}
	case alterColumnModifyFull:
		def, err := b.columnDefinition(after)
		if err != nil {
			return err
		}
		b.emit(table+" MODIFY COLUMN "+def, summary, typeChanged)
	case alterColumnMssql:
		if defaultChanged {
			return unsupported("SQL Server stores a default as a named constraint; drop the old constraint and add a new one")
		}
		if identityChanged {
			return unsupported("SQL Server cannot change a column to or from IDENTITY in place")
		}
		collation, err := b.collation(after)
		if err != nil {
			return err
		}
		nullability := " NULL"
		if !after.Nullable {
			nullability = " NOT NULL"
		}
		b.emit(table+" ALTER COLUMN "+col+" "+after.TypeName+collation+nullability, summary, typeChanged)
	case alterColumnOracle:
		return b.oracleAlterColumn(before, after, summary)
	default:
		if b.p.alterColumnUnsupportedMsg != "" {
			return unsupported("%s", b.p.alterColumnUnsupportedMsg)
		}
		return unsupported("%s cannot alter a column in place here", b.d.ID())
	}
	return nil
}

func (b *ddlBuilder) oracleAlterColumn(before, after ColumnSpec, summary string) error {
	if before.Identity != after.Identity {
		return unsupported("Oracle cannot change a column to or from auto-generated here")
	}
	clause := b.q(after.Name)
	typeChanged := !sameType(before.TypeName, after.TypeName)
	if typeChanged || !sameOptional(before.Collation, after.Collation) {
		collation, err := b.collation(after)
		if err != nil {
			return err
		}
		clause += " " + after.TypeName + collation
	}
	if !sameOptional(before.Default, after.Default) {
		if after.Default == nil {
			clause += " DEFAULT NULL"
		} else {
			clause += " DEFAULT " + *after.Default
		}
	}
	if before.Nullable != after.Nullable {
		if after.Nullable {
			clause += " NULL"
		} else {
			clause += " NOT NULL"
		}
	}
	b.emit("ALTER TABLE "+b.table()+" MODIFY ("+clause+")", summary, typeChanged)
	return nil
}

func referentialSQL(a engine.ReferentialAction) string {
	switch a {
	case engine.ReferentialNoAction:
		return "NO ACTION"
	case engine.ReferentialRestrict:
		return "RESTRICT"
	case engine.ReferentialCascade:
		return "CASCADE"
	case engine.ReferentialSetNull:
		return "SET NULL"
	case engine.ReferentialSetDefault:
		return "SET DEFAULT"
	case engine.ReferentialDefault:
		return ""
	}
	return ""
}

func (b *ddlBuilder) foreignKey(fk ForeignKeySpec) (string, error) {
	if len(fk.Columns) == 0 || len(fk.Columns) != len(fk.RefColumns) || fk.RefTable == "" {
		return "", errors.New("a foreign key needs matching columns and a referenced table")
	}
	refSchema := fk.RefSchema
	if refSchema == "" {
		refSchema = b.target.Schema
	}
	def := "FOREIGN KEY (" + b.columnList(fk.Columns) + ") " + b.references(fk, refSchema)
	rules, err := b.referentialRules(fk)
	if err != nil {
		return "", err
	}
	return b.named(fk.Name, def+rules), nil
}

func (b *ddlBuilder) references(fk ForeignKeySpec, refSchema string) string {
	// SQLite resolves REFERENCES in the table's own database and rejects a qualified name.
	if b.p.unqualifiedReferences {
		return "REFERENCES " + b.q(fk.RefTable) + " (" + b.columnList(fk.RefColumns) + ")"
	}
	return "REFERENCES " + b.d.QualifyTable(refSchema, fk.RefTable) + " (" + b.columnList(fk.RefColumns) + ")"
}

func (b *ddlBuilder) referentialRules(fk ForeignKeySpec) (string, error) {
	ruleFn := b.p.referentialRule
	if ruleFn == nil {
		ruleFn = standardReferentialRule
	}
	def := ""
	for _, rule := range []struct {
		event  string
		action engine.ReferentialAction
	}{{"DELETE", fk.OnDelete}, {"UPDATE", fk.OnUpdate}} {
		clause, err := ruleFn(rule.event, rule.action)
		if err != nil {
			return "", err
		}
		def += clause
	}
	return def, nil
}

func (b *ddlBuilder) unique(u UniqueSpec) (string, error) {
	if len(u.Columns) == 0 {
		return "", errors.New("a unique constraint needs columns")
	}
	return b.named(u.Name, "UNIQUE ("+b.columnList(u.Columns)+")"), nil
}

func (b *ddlBuilder) check(c CheckSpec) (string, error) {
	if strings.TrimSpace(c.Expression) == "" {
		return "", errors.New("a check constraint needs an expression")
	}
	return b.named(c.Name, "CHECK ("+c.Expression+")"), nil
}

func (b *ddlBuilder) addConstraint(kind, name string, build func() (string, error)) error {
	if b.p.addConstraintCheck != nil {
		if err := b.p.addConstraintCheck(kind); err != nil {
			return err
		}
	}
	def, err := build()
	if err != nil {
		return err
	}
	summary := "Add " + kind
	if name != "" {
		summary += " " + name
	}
	b.emit("ALTER TABLE "+b.table()+" ADD "+def, summary, false)
	return nil
}

func (b *ddlBuilder) dropConstraint(name string) error {
	if b.p.dropConstraintUnsupported != "" {
		return unsupported("%s", b.p.dropConstraintUnsupported)
	}
	if name == "" {
		return errors.New("a constraint name is required")
	}
	action := "DROP CONSTRAINT " + b.q(name)
	if b.p.dropConstraintByKind {
		action = b.mysqlDropConstraint(name)
	}
	b.emit("ALTER TABLE "+b.table()+" "+action, "Drop constraint "+name, true)
	return nil
}

func (b *ddlBuilder) mysqlDropConstraint(name string) string {
	if b.current != nil {
		for _, fk := range b.current.ForeignKeys {
			if fk.Name == name {
				return "DROP FOREIGN KEY " + b.q(name)
			}
		}
		for _, ix := range b.current.Indexes {
			if ix.Name == name {
				return "DROP INDEX " + b.q(name)
			}
		}
	}
	return "DROP CONSTRAINT " + b.q(name)
}
