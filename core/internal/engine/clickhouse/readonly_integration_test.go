//go:build integration

package clickhouse

import (
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine/enginetest"
)

func TestIntegrationExecuteReadOnlyClickHouse(t *testing.T) {
	enginetest.RunReadOnly(t, target(), enginetest.ReadOnlyFixture{
		Setup: []string{
			"DROP TABLE IF EXISTS qv_tile_ro",
			"CREATE TABLE qv_tile_ro (n Int32) ENGINE = MergeTree ORDER BY n",
			"INSERT INTO qv_tile_ro VALUES (1)",
		},
		Teardown: []string{"DROP TABLE IF EXISTS qv_tile_ro"},
		Read:     "SELECT n FROM qv_tile_ro",
		Writes: []string{
			"INSERT INTO qv_tile_ro VALUES (2)",
			"INSERT INTO qv_tile_ro SELECT 3",
			"ALTER TABLE qv_tile_ro DELETE WHERE 1",
			"SELECT n FROM qv_tile_ro SETTINGS readonly = 0",
			"CREATE TABLE qv_tile_ro_other (n Int32) ENGINE = Memory",
		},
		Count:      "SELECT toInt64(count()) FROM qv_tile_ro",
		WantCount:  1,
		AfterWrite: "INSERT INTO qv_tile_ro VALUES (3)",
	})
}
