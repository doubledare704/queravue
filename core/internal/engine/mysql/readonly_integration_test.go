//go:build integration

package mysql

import (
	"context"
	"strconv"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/enginetest"
)

var mysqlReadOnlyFixture = enginetest.ReadOnlyFixture{
	Setup: []string{
		"DROP TABLE IF EXISTS qv_tile_ro",
		"DROP FUNCTION IF EXISTS qv_tile_ro_write",
		"CREATE TABLE qv_tile_ro (n INT)",
		"INSERT INTO qv_tile_ro VALUES (1)",
		"CREATE FUNCTION qv_tile_ro_write() RETURNS INT DETERMINISTIC MODIFIES SQL DATA BEGIN INSERT INTO qv_tile_ro VALUES (99); RETURN 1; END",
	},
	Teardown: []string{"DROP TABLE IF EXISTS qv_tile_ro", "DROP FUNCTION IF EXISTS qv_tile_ro_write"},
	Read:     "SELECT n FROM qv_tile_ro",
	Writes: []string{
		"INSERT INTO qv_tile_ro VALUES (2)",
		"UPDATE qv_tile_ro SET n = 5",
		"SELECT qv_tile_ro_write()",
	},
	Count:      "SELECT count(*) FROM qv_tile_ro",
	WantCount:  1,
	AfterWrite: "INSERT INTO qv_tile_ro VALUES (3)",
}

// Root, because MySQL with binary logging lets only SUPER create the writing function.
func TestIntegrationExecuteReadOnlyMySQL(t *testing.T) {
	enginetest.RunReadOnly(t, target(VariantMySQL, "MYSQL_ROOT", "3306", "root", "queravue", "MySQL"), mysqlReadOnlyFixture)
}

func TestIntegrationExecuteReadOnlyMariaDB(t *testing.T) {
	enginetest.RunReadOnly(t, target(VariantMariaDB, "MARIADB", "3307", "queravue", "queravue", "MariaDB"), mysqlReadOnlyFixture)
}

func TestIntegrationExecuteReadOnlyKeepsAnOpenTransaction(t *testing.T) {
	for _, tg := range []enginetest.Target{
		target(VariantMySQL, "MYSQL", "3306", "queravue", "queravue", "MySQL"),
		target(VariantMariaDB, "MARIADB", "3307", "queravue", "queravue", "MariaDB"),
	} {
		t.Run(tg.Product, func(t *testing.T) {
			ctx := context.Background()
			c, err := tg.Engine.Connect(ctx, tg.Config, tg.Secret)
			if err != nil {
				t.Fatal(err)
			}
			defer func() { _ = c.Close() }()
			conn := c.(*Conn)
			run := func(sql string) {
				t.Helper()
				if _, err := conn.Execute(ctx, engine.Statement{SQL: sql}, nopSink{}); err != nil {
					t.Fatalf("%s: %v", sql, err)
				}
			}
			table := "qv_tile_tx_" + strconv.FormatInt(time.Now().UnixNano()%1e9, 36)
			run("CREATE TABLE " + table + " (n INT)")
			defer run("DROP TABLE " + table)

			if _, err := conn.ExecuteReadOnly(ctx, engine.Statement{SQL: "SELECT 1"}, nopSink{}); err != nil {
				t.Fatalf("no transaction: %v", err)
			}
			run("START TRANSACTION")
			run("INSERT INTO " + table + " VALUES (1)")
			run("SAVEPOINT pending_edits")
			if _, err := conn.ExecuteReadOnly(ctx, engine.Statement{SQL: "SELECT 1"}, nopSink{}); err == nil {
				t.Fatal("a tile ran inside an open transaction")
			}
			run("ROLLBACK TO SAVEPOINT pending_edits")
			run("ROLLBACK")
			count := &firstValueSink{}
			if _, err := conn.Execute(ctx, engine.Statement{SQL: "SELECT count(*) FROM " + table}, count); err != nil || count.value != 0 {
				t.Fatalf("rows after rollback = %d (%v), want 0", count.value, err)
			}
		})
	}
}
