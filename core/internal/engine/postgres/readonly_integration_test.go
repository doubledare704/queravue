//go:build integration

package postgres

import (
	"testing"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/enginetest"
)

func readOnlyFixture(function bool) enginetest.ReadOnlyFixture {
	f := enginetest.ReadOnlyFixture{
		Setup: []string{
			"DROP TABLE IF EXISTS qv_tile_ro",
			"DROP SEQUENCE IF EXISTS qv_tile_ro_seq",
			"CREATE TABLE qv_tile_ro (n INT)",
			"CREATE SEQUENCE qv_tile_ro_seq",
			"INSERT INTO qv_tile_ro VALUES (1)",
		},
		Teardown: []string{"DROP TABLE IF EXISTS qv_tile_ro", "DROP TABLE IF EXISTS qv_tile_ro_other", "DROP SEQUENCE IF EXISTS qv_tile_ro_seq"},
		Read:     "SELECT n FROM qv_tile_ro",
		Writes: []string{
			"INSERT INTO qv_tile_ro VALUES (2)",
			"WITH x AS (DELETE FROM qv_tile_ro RETURNING n) SELECT count(*) FROM x",
			"SELECT nextval('qv_tile_ro_seq')",
			"CREATE TABLE qv_tile_ro_other (n INT)",
		},
		Count:      "SELECT count(*) FROM qv_tile_ro",
		WantCount:  1,
		AfterWrite: "INSERT INTO qv_tile_ro VALUES (3)",
	}
	if function {
		f.Setup = append(f.Setup, `CREATE OR REPLACE FUNCTION qv_tile_ro_write() RETURNS int LANGUAGE plpgsql AS $$
BEGIN INSERT INTO qv_tile_ro VALUES (99); RETURN 1; END $$`)
		f.Teardown = append(f.Teardown, "DROP FUNCTION IF EXISTS qv_tile_ro_write()")
		f.Writes = append(f.Writes, "SELECT qv_tile_ro_write()", "SELECT set_config('default_transaction_read_only', 'off', false), qv_tile_ro_write()")
	}
	return f
}

func TestIntegrationExecuteReadOnlyPostgres(t *testing.T) {
	params, secret := pgParams()
	enginetest.RunReadOnly(t, enginetest.Target{Engine: New(VariantPostgres), Config: engine.Config{EngineID: IDPostgres, Params: params}, Secret: secret}, readOnlyFixture(true))
}

func TestIntegrationExecuteReadOnlyCockroach(t *testing.T) {
	get := func(k, def string) string {
		if v := envOr(k); v != "" {
			return v
		}
		return def
	}
	enginetest.RunReadOnly(t, enginetest.Target{Engine: New(VariantCockroach), Config: engine.Config{EngineID: IDCockroach, Params: map[string]string{
		ParamHost:     get("CRDB_HOST", "127.0.0.1"),
		ParamPort:     get("CRDB_PORT", "26257"),
		ParamUser:     get("CRDB_USER", "root"),
		ParamDatabase: get("CRDB_DB", "queravue"),
		ParamSSLMode:  "disable",
	}}, Secret: engine.NewSecret(get("CRDB_PASSWORD", ""))}, readOnlyFixture(false))
}
