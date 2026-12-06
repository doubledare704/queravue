package schemadiff

import (
	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func columnSpec(c engine.ColumnDef) *pb.ColumnSpec {
	return &pb.ColumnSpec{
		Name: c.Name, TypeName: c.TypeName, Nullable: c.Nullable,
		DefaultExpression: c.DefaultValue, Identity: c.Identity, Collation: c.Collation,
	}
}

func indexSpec(ix Index) *pb.IndexSpec {
	keys := make([]*pb.IndexKey, len(ix.Columns))
	for i, c := range ix.Columns {
		kind := pb.IndexKeyKind_INDEX_KEY_KIND_ASCENDING
		if i < len(ix.Descending) && ix.Descending[i] {
			kind = pb.IndexKeyKind_INDEX_KEY_KIND_DESCENDING
		}
		keys[i] = &pb.IndexKey{Name: c, Kind: kind}
	}
	return &pb.IndexSpec{Name: ix.Name, Keys: keys, Unique: ix.IsUnique, Method: ix.Method, PartialPredicate: ix.Predicate}
}

func foreignKeySpec(schema string, fk engine.ForeignKeyDef) *pb.ForeignKeySpec {
	return &pb.ForeignKeySpec{
		Name: fk.Name, Columns: fk.Columns,
		ReferencedTable:   &pb.TableRef{Schema: orDefault(fk.ReferencedSchema, schema), Table: fk.ReferencedTable},
		ReferencedColumns: fk.ReferencedColumns,
		OnDelete:          protoAction(fk.OnDelete), OnUpdate: protoAction(fk.OnUpdate),
	}
}

func orDefault(v, fallback string) string {
	if v == "" {
		return fallback
	}
	return v
}

func protoAction(a engine.ReferentialAction) pb.ReferentialAction {
	switch a {
	case engine.ReferentialNoAction:
		return pb.ReferentialAction_REFERENTIAL_ACTION_NO_ACTION
	case engine.ReferentialRestrict:
		return pb.ReferentialAction_REFERENTIAL_ACTION_RESTRICT
	case engine.ReferentialCascade:
		return pb.ReferentialAction_REFERENTIAL_ACTION_CASCADE
	case engine.ReferentialSetNull:
		return pb.ReferentialAction_REFERENTIAL_ACTION_SET_NULL
	case engine.ReferentialSetDefault:
		return pb.ReferentialAction_REFERENTIAL_ACTION_SET_DEFAULT
	}
	return pb.ReferentialAction_REFERENTIAL_ACTION_UNSPECIFIED
}

func tableDesign(t Table) *pb.TableDesign {
	d := &pb.TableDesign{PrimaryKeyColumns: t.primaryKey()}
	for _, c := range t.Columns {
		d.Columns = append(d.Columns, columnSpec(c))
	}
	for _, u := range t.Uniques {
		d.Uniques = append(d.Uniques, &pb.UniqueSpec{Name: u.Name, Columns: u.Columns})
	}
	for _, c := range t.Checks {
		d.Checks = append(d.Checks, &pb.CheckSpec{Name: c.Name, Expression: c.Expression})
	}
	for _, ix := range t.Indexes {
		d.Indexes = append(d.Indexes, indexSpec(ix))
	}
	return d
}
