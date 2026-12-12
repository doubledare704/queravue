//go:build integration

package oracle

import (
	"context"
	"strconv"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/enginetest"
)

const dropReadOnlyTable = "BEGIN EXECUTE IMMEDIATE 'DROP TABLE qv_tile_ro'; EXCEPTION WHEN OTHERS THEN NULL; END;"

func TestIntegrationExecuteReadOnlyOracle(t *testing.T) {
	enginetest.RunReadOnly(t, target(), enginetest.ReadOnlyFixture{
		Setup: []string{
			dropReadOnlyTable,
			"CREATE TABLE qv_tile_ro (n NUMBER(10))",
			"INSERT INTO qv_tile_ro VALUES (1)",
			"CREATE OR REPLACE FUNCTION qv_tile_ro_write RETURN NUMBER IS BEGIN INSERT INTO qv_tile_ro VALUES (99); RETURN 1; END;",
			// A read-only transaction cannot read a table created moments before it (ORA-01466).
			"BEGIN DBMS_SESSION.SLEEP(3); END;",
		},
		Teardown: []string{dropReadOnlyTable, "BEGIN EXECUTE IMMEDIATE 'DROP FUNCTION qv_tile_ro_write'; EXCEPTION WHEN OTHERS THEN NULL; END;"},
		Read:     "SELECT n FROM qv_tile_ro",
		Writes: []string{
			"INSERT INTO qv_tile_ro VALUES (2)",
			"UPDATE qv_tile_ro SET n = 5",
			"SELECT qv_tile_ro_write() FROM dual",
		},
		Count:      "SELECT CAST(COUNT(*) AS NUMBER(10)) FROM qv_tile_ro",
		WantCount:  1,
		AfterWrite: "INSERT INTO qv_tile_ro VALUES (3)",
	})
}

func connectAs(t *testing.T, user, password string) *Conn {
	t.Helper()
	tg := target()
	tg.Config.Params[ParamUser] = user
	ctx, cancel := context.WithTimeout(context.Background(), 20*time.Second)
	defer cancel()
	c, err := tg.Engine.Connect(ctx, tg.Config, engine.NewSecret(password))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = c.Close() })
	return c.(*Conn)
}

func TestIntegrationAccountIsReadOnlyOracle(t *testing.T) {
	ctx := context.Background()
	admin := connectAs(t, "system", env("ORACLE_PASSWORD", "Queravue_dev1"))
	run := func(sql string) {
		t.Helper()
		if _, err := admin.Execute(ctx, engine.Statement{SQL: sql}, discard{}); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	suffix := strconv.FormatInt(time.Now().UnixNano()%1e9, 36)
	reader, publicFn := "qv_tile_reader_"+suffix, "qv_tile_public_"+suffix
	run(`CREATE USER ` + reader + ` IDENTIFIED BY "Reader_pw1"`)
	t.Cleanup(func() {
		_, _ = admin.Execute(ctx, engine.Statement{SQL: "DROP USER " + reader + " CASCADE"}, discard{})
	})
	run("GRANT CREATE SESSION TO " + reader)
	run(`GRANT SELECT ON queravue."customers" TO ` + reader)

	check := func(c *Conn, want bool, who string) {
		t.Helper()
		got, err := c.AccountIsReadOnly(ctx)
		if err != nil || got != want {
			t.Errorf("%s: read-only = %v (%v), want %v", who, got, err, want)
		}
	}
	check(connectAs(t, target().Config.Params[ParamUser], env("ORACLE_APP_PASSWORD", "queravue")), false, "schema owner")
	check(connectAs(t, reader, "Reader_pw1"), true, "reader")

	run("CREATE FUNCTION queravue." + publicFn + " RETURN NUMBER IS BEGIN RETURN 1; END;")
	t.Cleanup(func() {
		_, _ = admin.Execute(ctx, engine.Statement{SQL: "DROP FUNCTION queravue." + publicFn}, discard{})
	})
	run("GRANT EXECUTE ON queravue." + publicFn + " TO PUBLIC")
	check(connectAs(t, reader, "Reader_pw1"), false, "reader with EXECUTE through PUBLIC")
	run("DROP FUNCTION queravue." + publicFn)

	run(`GRANT INSERT ON queravue."customers" TO ` + reader)
	check(connectAs(t, reader, "Reader_pw1"), false, "reader with INSERT")
}
