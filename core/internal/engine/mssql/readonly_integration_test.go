//go:build integration

package mssql

import (
	"context"
	"strconv"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func connectAs(t *testing.T, user, password string) *Conn {
	t.Helper()
	tg := target()
	tg.Config.Params[ParamUser] = user
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()
	c, err := tg.Engine.Connect(ctx, tg.Config, engine.NewSecret(password))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = c.Close() })
	return c.(*Conn)
}

func TestIntegrationAccountIsReadOnlyMSSQL(t *testing.T) {
	ctx := context.Background()
	tg := target()
	admin := connectAs(t, tg.Config.Params[ParamUser], tg.Secret.Reveal())
	run := func(sql string) {
		t.Helper()
		if _, err := admin.Execute(ctx, engine.Statement{SQL: sql}, &collectRows{}); err != nil {
			t.Fatalf("%s: %v", sql, err)
		}
	}
	suffix := strconv.FormatInt(time.Now().UnixNano()%1e9, 36)
	reader, role, schema := "qv_tile_reader_"+suffix, "qv_tile_role_"+suffix, "qv_tile_schema_"+suffix
	run("CREATE LOGIN " + reader + " WITH PASSWORD = 'Reader_pw1!', CHECK_POLICY = OFF")
	t.Cleanup(func() { _, _ = admin.Execute(ctx, engine.Statement{SQL: "DROP LOGIN " + reader}, &collectRows{}) })
	run("CREATE USER " + reader + " FOR LOGIN " + reader)
	t.Cleanup(func() { _, _ = admin.Execute(ctx, engine.Statement{SQL: "DROP USER " + reader}, &collectRows{}) })
	run("ALTER ROLE db_datareader ADD MEMBER " + reader)
	connect := func() *Conn { return connectAs(t, reader, "Reader_pw1!") }

	check := func(want bool, who string, c *Conn) {
		t.Helper()
		got, err := c.AccountIsReadOnly(ctx)
		if err != nil || got != want {
			t.Errorf("%s: read-only = %v (%v), want %v", who, got, err, want)
		}
	}
	check(false, "sa", admin)
	check(true, "db_datareader", connect())
	run("GRANT INSERT ON dbo.customers TO " + reader)
	check(false, "reader with INSERT on a table", connect())
	run("REVOKE INSERT ON dbo.customers FROM " + reader)
	run("GRANT EXECUTE TO " + reader)
	check(false, "reader with EXECUTE", connect())
	run("REVOKE EXECUTE FROM " + reader)

	run("CREATE ROLE " + role)
	t.Cleanup(func() { _, _ = admin.Execute(ctx, engine.Statement{SQL: "DROP ROLE " + role}, &collectRows{}) })
	run("CREATE SCHEMA " + schema + " AUTHORIZATION " + role)
	t.Cleanup(func() { _, _ = admin.Execute(ctx, engine.Statement{SQL: "DROP SCHEMA " + schema}, &collectRows{}) })
	run("ALTER ROLE " + role + " ADD MEMBER " + reader)
	check(false, "member of a role that owns a schema", connect())
	run("ALTER ROLE " + role + " DROP MEMBER " + reader)

	run("CREATE TABLE " + schema + ".owned (n int)")
	t.Cleanup(func() {
		_, _ = admin.Execute(ctx, engine.Statement{SQL: "DROP TABLE " + schema + ".owned"}, &collectRows{})
	})
	run("ALTER AUTHORIZATION ON OBJECT::" + schema + ".owned TO " + reader)
	check(false, "owner of a table", connect())
	run("ALTER AUTHORIZATION ON OBJECT::" + schema + ".owned TO SCHEMA OWNER")

	run("ALTER ROLE db_datawriter ADD MEMBER " + reader)
	check(false, "db_datawriter", connect())
}
