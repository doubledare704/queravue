//go:build integration

package mysql

import (
	"testing"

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
