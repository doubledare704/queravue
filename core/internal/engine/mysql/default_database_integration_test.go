//go:build integration

package mysql

import (
	"context"
	"slices"
	"testing"
	"time"
)

func TestIntegrationEmptyDatabaseMeansConnectionDatabase(t *testing.T) {
	for _, tg := range []struct {
		name string
		v    Variant
		pfx  string
		port string
	}{{"mysql", VariantMySQL, "MYSQL", "3306"}, {"mariadb", VariantMariaDB, "MARIADB", "3307"}} {
		t.Run(tg.name, func(t *testing.T) {
			target := target(tg.v, tg.pfx, tg.port, "queravue", "queravue", tg.name)
			ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
			defer cancel()
			conn, err := target.Engine.Connect(ctx, target.Config, target.Secret)
			if err != nil {
				t.Fatal(err)
			}
			defer func() { _ = conn.Close() }()
			c := conn.(*Conn)

			named, err := c.ListObjects(ctx, target.Database, "")
			if err != nil {
				t.Fatal(err)
			}
			if len(named) == 0 {
				t.Skipf("database %q has no tables to compare against", target.Database)
			}

			schemas, err := c.ListSchemas(ctx, "")
			if err != nil {
				t.Fatal(err)
			}
			if !slices.Equal(schemas, []string{target.Database}) {
				t.Fatalf("ListSchemas(\"\") = %v, want [%s]", schemas, target.Database)
			}
			objects, err := c.ListObjects(ctx, "", "")
			if err != nil {
				t.Fatal(err)
			}
			if len(objects) != len(named) {
				t.Fatalf("ListObjects(\"\", \"\") returned %d objects, want %d", len(objects), len(named))
			}
			columns, err := c.ListColumns(ctx, "", "")
			if err != nil {
				t.Fatal(err)
			}
			if len(columns) == 0 {
				t.Fatal("ListColumns(\"\", \"\") returned no columns")
			}
		})
	}
}
