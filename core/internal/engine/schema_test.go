package engine

import "testing"

func TestTableDetailsComputeEditability(t *testing.T) {
	tests := []struct {
		name       string
		details    TableDetails
		wantEdit   bool
		wantReason string
	}{
		{
			name:       "view",
			details:    TableDetails{Type: ObjectTypeView},
			wantEdit:   false,
			wantReason: "Views are read-only.",
		},
		{
			name:       "materialized view",
			details:    TableDetails{Type: ObjectTypeMaterializedView},
			wantEdit:   false,
			wantReason: "Views and materialized views are read-only.",
		},
		{
			name: "primary key",
			details: TableDetails{
				Type:    ObjectTypeTable,
				Columns: []ColumnDef{{Name: "id", IsPrimaryKey: true}},
			},
			wantEdit: true,
		},
		{
			name: "unique not null index",
			details: TableDetails{
				Type:    ObjectTypeTable,
				Columns: []ColumnDef{{Name: "email", Nullable: false}},
				Indexes: []IndexDef{{Name: "u_email", IsUnique: true, Columns: []string{"email"}}},
			},
			wantEdit: true,
		},
		{
			name: "unique nullable index rejected",
			details: TableDetails{
				Type:    ObjectTypeTable,
				Columns: []ColumnDef{{Name: "email", Nullable: true}},
				Indexes: []IndexDef{{Name: "u_email", IsUnique: true, Columns: []string{"email"}}},
			},
			wantEdit:   false,
			wantReason: "Table has no primary key or unique NOT NULL column. Edits are disabled.",
		},
		{
			name: "no key",
			details: TableDetails{
				Type:    ObjectTypeTable,
				Columns: []ColumnDef{{Name: "body", Nullable: false}},
			},
			wantEdit:   false,
			wantReason: "Table has no primary key or unique NOT NULL column. Edits are disabled.",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			d := tc.details
			d.ComputeEditability()
			if d.CanEdit != tc.wantEdit || d.EditDisabledReason != tc.wantReason {
				t.Errorf("ComputeEditability() = (%v, %q), want (%v, %q)", d.CanEdit, d.EditDisabledReason, tc.wantEdit, tc.wantReason)
			}
		})
	}
}
