//go:build integration

package schemadiff

import (
	"context"
	"database/sql"
	"fmt"
	"os"
	"sort"
	"testing"

	_ "github.com/go-sql-driver/mysql"
)

func TestIntegrationMySQLFamilyChecksOneRowEach(t *testing.T) {
	cases := []struct {
		name, envPrefix, port string
		sameNameInBothTables  bool
	}{
		{"mysql", "MYSQL", "3306", false},
		{"mariadb", "MARIADB", "3307", true},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			host, port := envOr(tc.envPrefix+"_HOST", "127.0.0.1"), envOr(tc.envPrefix+"_PORT", tc.port)
			password := envOr(tc.envPrefix+"_PASSWORD", "queravue")
			db, err := sql.Open("mysql", fmt.Sprintf("root:%s@tcp(%s:%s)/", envOr(tc.envPrefix+"_ROOT_PASSWORD", password), host, port))
			if err != nil {
				t.Fatal(err)
			}
			defer db.Close()
			ctx := context.Background()
			if err := db.PingContext(ctx); err != nil {
				t.Skipf("%s not reachable: %v", tc.name, err)
			}
			schema := "schemadiff_checks_" + tc.name
			second := "c_b"
			if tc.sameNameInBothTables {
				second = "c_a"
			}
			for _, stmt := range []string{
				"DROP DATABASE IF EXISTS " + schema,
				"CREATE DATABASE " + schema,
				"CREATE TABLE " + schema + ".a (id INT, CONSTRAINT c_a CHECK (id > 0))",
				"CREATE TABLE " + schema + ".b (id INT, CONSTRAINT " + second + " CHECK (id < 100))",
			} {
				if _, err := db.ExecContext(ctx, stmt); err != nil {
					t.Fatalf("%s: %v", stmt, err)
				}
			}
			defer db.ExecContext(ctx, "DROP DATABASE IF EXISTS "+schema)

			snap, err := Read(ctx, FromSQL(db), MySQL, schema)
			if err != nil {
				t.Fatal(err)
			}
			var got []string
			for _, table := range snap.Tables {
				for _, c := range table.Checks {
					got = append(got, table.Name+"."+c.Name)
				}
			}
			sort.Strings(got)
			want := []string{"a.c_a", "b." + second}
			if fmt.Sprint(got) != fmt.Sprint(want) {
				t.Fatalf("checks = %v, want %v", got, want)
			}
		})
	}
}

func envOr(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}
