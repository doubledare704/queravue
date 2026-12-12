//go:build integration

package mssql

import (
	"context"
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
	drop := []string{
		"IF USER_ID('qv_tile_reader') IS NOT NULL DROP USER qv_tile_reader",
		"IF SUSER_ID('qv_tile_reader') IS NOT NULL DROP LOGIN qv_tile_reader",
	}
	for _, sql := range drop {
		run(sql)
	}
	t.Cleanup(func() {
		for _, sql := range drop {
			_, _ = admin.Execute(ctx, engine.Statement{SQL: sql}, &collectRows{})
		}
	})
	run("CREATE LOGIN qv_tile_reader WITH PASSWORD = 'Reader_pw1!', CHECK_POLICY = OFF")
	run("CREATE USER qv_tile_reader FOR LOGIN qv_tile_reader")
	run("ALTER ROLE db_datareader ADD MEMBER qv_tile_reader")

	check := func(want bool, who string, c *Conn) {
		t.Helper()
		got, err := c.AccountIsReadOnly(ctx)
		if err != nil || got != want {
			t.Errorf("%s: read-only = %v (%v), want %v", who, got, err, want)
		}
	}
	check(false, "sa", admin)
	check(true, "db_datareader", connectAs(t, "qv_tile_reader", "Reader_pw1!"))
	run("GRANT INSERT ON dbo.customers TO qv_tile_reader")
	check(false, "reader with INSERT on a table", connectAs(t, "qv_tile_reader", "Reader_pw1!"))
	run("REVOKE INSERT ON dbo.customers FROM qv_tile_reader")
	run("GRANT EXECUTE TO qv_tile_reader")
	check(false, "reader with EXECUTE", connectAs(t, "qv_tile_reader", "Reader_pw1!"))
	run("REVOKE EXECUTE FROM qv_tile_reader")
	run("ALTER ROLE db_datawriter ADD MEMBER qv_tile_reader")
	check(false, "db_datawriter", connectAs(t, "qv_tile_reader", "Reader_pw1!"))
}
