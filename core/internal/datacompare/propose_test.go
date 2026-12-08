package datacompare

import (
	"slices"
	"testing"
)

func TestMatchTables(t *testing.T) {
	tests := []struct {
		name           string
		source, target []string
		want           []tableMatch
	}{
		{"exact names", []string{"a", "b"}, []string{"b", "a", "c"}, []tableMatch{{"a", "a"}, {"b", "b"}}},
		{"case only", []string{"Orders"}, []string{"orders"}, []tableMatch{{"Orders", "orders"}}},
		{"exact wins over case", []string{"Orders", "orders"}, []string{"orders"}, []tableMatch{{"orders", "orders"}}},
		{"ambiguous on the source", []string{"Orders", "ORDERS"}, []string{"orders"}, nil},
		{"ambiguous on the target", []string{"Orders"}, []string{"orders", "ORDERS"}, nil},
		{"one side only", []string{"a"}, []string{"b"}, nil},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			if got := matchTables(tt.source, tt.target); !slices.Equal(got, tt.want) {
				t.Errorf("matchTables = %v, want %v", got, tt.want)
			}
		})
	}
}
