package sqldialect

import (
	"errors"
	"fmt"
	"regexp"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

var simpleName = regexp.MustCompile(`^[A-Za-z0-9_.-]+$`)

// UnsupportedError means the dialect cannot express a change; Reason is shown to the user.
type UnsupportedError struct{ Reason string }

func (e *UnsupportedError) Error() string { return e.Reason }

func unsupported(format string, args ...any) error {
	return &UnsupportedError{Reason: fmt.Sprintf(format, args...)}
}

// BuildDDL turns changes into statements, in order. current is the table as
// the server reports it, or nil when unknown, for example before CreateTable.
func BuildDDL(d Dialect, target Target, current *engine.TableDetails, changes []Change) (Script, error) {
	b := &ddlBuilder{d: d, p: ddlProfileFor(d), target: target, current: current}
	b.script.Transactional = !b.p.nonTransactional
	if !b.script.Transactional {
		b.warn("This server commits each DDL statement as it runs. If a statement fails, the earlier ones stay applied.")
	}
	if b.p.foldReferences {
		changes = foldSQLiteReferences(changes)
	}
	if err := b.rebuildIfNeeded(changes); err != nil {
		return Script{}, err
	}
	if b.p.warnAlterDependencies {
		b.warnAboutDuckDBDependencies(changes)
	}
	for i, ch := range changes {
		if b.rebuilt {
			break
		}
		if err := b.apply(ch); err != nil {
			var u *UnsupportedError
			if errors.As(err, &u) {
				return Script{}, &UnsupportedError{Reason: fmt.Sprintf("change %d: %s", i+1, u.Reason)}
			}
			return Script{}, fmt.Errorf("change %d: %w", i+1, err)
		}
	}
	if len(b.script.Statements) == 0 {
		return Script{}, errors.New("no changes to apply")
	}
	return b.script, nil
}

type ddlBuilder struct {
	d       Dialect
	p       ddlProfile
	target  Target
	current *engine.TableDetails
	script  Script
	rebuilt bool
}

func (b *ddlBuilder) warn(msg string) { b.script.Warnings = append(b.script.Warnings, msg) }

func (b *ddlBuilder) emit(sql, summary string, destructive bool) {
	if !strings.HasSuffix(sql, ";") {
		sql += ";"
	}
	b.script.Statements = append(b.script.Statements, Statement{SQL: sql, Destructive: destructive, Summary: summary})
}

func (b *ddlBuilder) q(name string) string { return b.d.QuoteIdent(name) }

func (b *ddlBuilder) table() string {
	return b.d.QualifyTableIn(b.target.Database, b.target.Schema, b.target.Table)
}

func (b *ddlBuilder) apply(ch Change) error {
	switch c := ch.(type) {
	case CreateTable:
		return b.createTable(c.Design)
	case DropTable:
		b.emit("DROP TABLE "+b.table(), "Drop table "+b.target.Table, true)
	case RenameTable:
		return b.renameTable(c.NewName)
	case AddColumn:
		return b.addColumn(c.Column)
	case referencingColumn:
		return b.addReferencingColumn(c)
	case DropColumn:
		b.emit("ALTER TABLE "+b.table()+" DROP COLUMN "+b.q(c.Name), "Drop column "+c.Name, true)
	case RenameColumn:
		b.renameColumn(c.From, c.To)
	case AlterColumn:
		return b.alterColumn(c.Before, c.After)
	case AddForeignKey:
		return b.addConstraint("foreign key", c.ForeignKey.Name, func() (string, error) { return b.foreignKey(c.ForeignKey) })
	case AddUnique:
		return b.addConstraint("unique constraint", c.Unique.Name, func() (string, error) { return b.unique(c.Unique) })
	case AddCheck:
		return b.addConstraint("check constraint", c.Check.Name, func() (string, error) { return b.check(c.Check) })
	case DropConstraint:
		return b.dropConstraint(c.Name)
	case AddIndex:
		return b.addIndex(c.Index, false)
	case DropIndex:
		b.emit(b.d.DropIndex(b.target.Database, b.target.Schema, b.target.Table, c.Name), "Drop index "+c.Name, true)
	default:
		return fmt.Errorf("unknown change %T", ch)
	}
	return nil
}

func (b *ddlBuilder) createTable(design TableDesign) error {
	if len(design.Columns) == 0 {
		return errors.New("a table needs at least one column")
	}
	sqliteRowid := ""
	lines := make([]string, 0, len(design.Columns)+len(design.Uniques)+len(design.Checks)+len(design.ForeignKeys)+1)
	for _, col := range design.Columns {
		if b.p.inlineRowidIdentity && col.Identity {
			if len(design.PrimaryKey) != 1 || design.PrimaryKey[0] != col.Name || !strings.EqualFold(strings.TrimSpace(col.TypeName), "integer") {
				return unsupported("SQLite allows an auto-increment column only as a single-column INTEGER primary key")
			}
			sqliteRowid = col.Name
			lines = append(lines, b.q(col.Name)+" INTEGER PRIMARY KEY AUTOINCREMENT")
			continue
		}
		def, err := b.columnDefinition(col)
		if err != nil {
			return err
		}
		lines = append(lines, def)
	}
	if len(design.PrimaryKey) > 0 && sqliteRowid == "" {
		pk := "PRIMARY KEY (" + b.columnList(design.PrimaryKey) + ")"
		lines = append(lines, b.named(design.PrimaryKeyName, pk))
	}
	for _, u := range design.Uniques {
		def, err := b.unique(u)
		if err != nil {
			return err
		}
		lines = append(lines, def)
	}
	for _, ck := range design.Checks {
		def, err := b.check(ck)
		if err != nil {
			return err
		}
		lines = append(lines, def)
	}
	for _, fk := range design.ForeignKeys {
		def, err := b.foreignKey(fk)
		if err != nil {
			return err
		}
		lines = append(lines, def)
	}
	b.emit("CREATE TABLE "+b.table()+" (\n  "+strings.Join(lines, ",\n  ")+"\n)", "Create table "+b.target.Table, false)
	for _, ix := range design.Indexes {
		if err := b.addIndex(ix, true); err != nil {
			return err
		}
	}
	return nil
}

func (b *ddlBuilder) named(name, definition string) string {
	if name == "" || (b.p.omitPrimaryKeyName && strings.HasPrefix(definition, "PRIMARY KEY")) {
		return definition
	}
	return "CONSTRAINT " + b.q(name) + " " + definition
}

func (b *ddlBuilder) columnList(cols []string) string {
	quoted := make([]string, len(cols))
	for i, c := range cols {
		quoted[i] = b.q(c)
	}
	return strings.Join(quoted, ", ")
}

func (b *ddlBuilder) collation(col ColumnSpec) (string, error) {
	if col.Collation == nil || *col.Collation == "" {
		return "", nil
	}
	name := *col.Collation
	if !simpleName.MatchString(name) {
		return "", fmt.Errorf("invalid collation name %q", name)
	}
	if b.p.quoteCollation {
		return " COLLATE " + b.q(name), nil
	}
	return " COLLATE " + name, nil
}

func (b *ddlBuilder) columnDefinition(col ColumnSpec) (string, error) {
	if col.Name == "" || strings.TrimSpace(col.TypeName) == "" {
		return "", errors.New("a column needs a name and a type")
	}
	collation, err := b.collation(col)
	if err != nil {
		return "", err
	}
	def := b.q(col.Name) + " " + col.TypeName + collation
	if b.p.oracleColumnDef {
		return b.oracleColumnDefinition(def, col)
	}
	if col.Identity && b.p.sequenceIdentity {
		return b.duckdbIdentityDefinition(def, col)
	}
	if col.Identity {
		if b.p.identityClause == "" {
			return "", unsupported("%s cannot add an auto-generated column here", b.d.ID())
		}
		def += b.p.identityClause
	}
	switch {
	case !col.Nullable:
		def += " NOT NULL"
	case b.p.explicitNull:
		def += " NULL"
	}
	if col.Default != nil {
		def += " DEFAULT " + *col.Default
	}
	return def, nil
}

// Oracle requires DEFAULT before identity before NOT NULL.
func (b *ddlBuilder) oracleColumnDefinition(def string, col ColumnSpec) (string, error) {
	if col.Identity && col.Default != nil {
		return "", unsupported("Oracle does not allow a default on an auto-generated column")
	}
	if col.Default != nil {
		def += " DEFAULT " + *col.Default
	}
	if col.Identity {
		def += b.p.identityClause
	}
	if !col.Nullable {
		def += " NOT NULL"
	}
	return def, nil
}

func (b *ddlBuilder) addIndex(spec engine.IndexSpec, onNewTable bool) error {
	sql, warnings, err := b.d.CreateIndex(b.target.Database, b.target.Schema, b.target.Table, spec)
	if err != nil {
		return err
	}
	name := spec.Name
	if name == "" {
		name = DefaultIndexName(b.target.Table, spec.Keys)
	}
	b.emit(sql, "Add index "+name, false)
	if !onNewTable {
		for _, w := range warnings {
			b.warn(w)
		}
	}
	return nil
}

func quoteString(s string) string { return "'" + strings.ReplaceAll(s, "'", "''") + "'" }
