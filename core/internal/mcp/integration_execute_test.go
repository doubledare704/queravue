//go:build integration

package mcp

import (
	"path/filepath"
	"strconv"
	"testing"
	"time"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/engine/postgres"
	"github.com/doubledare704/queravue/core/internal/engine/sqlite"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func writeScenario(t *testing.T, e engine.Engine, conn engine.Conn) {
	table := "qv_mcp_wr_" + strconv.FormatInt(time.Now().UnixNano()%1e9, 36)
	execute(t, conn, "CREATE TABLE "+table+" (id INT PRIMARY KEY, note VARCHAR(100))")
	t.Cleanup(func() { execute(t, conn, "DROP TABLE "+table) })

	desc := e.Descriptor()
	b := liveBackend{rec: connections.Connection{ID: "live", Name: "live", EngineID: desc.ID, McpAccess: connections.McpAccessReadWrite}, conn: conn, desc: desc}
	approvals := NewApprovals(ApprovalsConfig{})
	defer approvals.Close()
	session := connect(t, NewServer(Config{Backend: b, Approvals: approvals}), "integration")
	events, stop := approvals.Watch()
	defer stop()
	go func() {
		for ev := range events {
			if p := ev.GetPending(); p != nil {
				decision := queravuev1.ApprovalDecision_APPROVAL_DECISION_DENY
				if p.GetStatement() == "INSERT INTO "+table+" VALUES (1, 'approved')" {
					decision = queravuev1.ApprovalDecision_APPROVAL_DECISION_APPROVE
				}
				approvals.Decide(p.GetId(), decision)
			}
		}
	}()
	run := func(sql string) *mcpsdk.CallToolResult {
		res, err := session.CallTool(t.Context(), &mcpsdk.CallToolParams{Name: "execute", Arguments: map[string]any{"connection": "live", "sql": sql}})
		if err != nil {
			t.Fatal(err)
		}
		return res
	}
	if res := run("INSERT INTO " + table + " VALUES (1, 'approved')"); res.IsError || decode[executeOut](t, res).RowsAffected != 1 {
		t.Fatalf("approved insert: %s", text(res))
	}
	if got := errorKind(run("INSERT INTO " + table + " VALUES (2, 'denied')")); got != "DENIED" {
		t.Errorf("denied insert: %q", got)
	}
	h := &harness{t: t, session: session}
	if n := decode[runQueryOut](t, h.call("run_query", map[string]any{"connection": "live", "sql": "SELECT count(*) FROM " + table})).Rows[0][0]; n != float64(1) {
		t.Errorf("rows after one approved and one denied insert: %v", n)
	}
}

func TestIntegrationExecutePostgres(t *testing.T) {
	e := postgres.New(postgres.VariantPostgres)
	conn := connectLive(t, e, engine.Config{EngineID: postgres.IDPostgres, Params: map[string]string{
		postgres.ParamHost: env("PG_HOST", "127.0.0.1"), postgres.ParamPort: env("PG_PORT", "5432"),
		postgres.ParamUser: env("PG_USER", "queravue"), postgres.ParamDatabase: env("PG_DB", "queravue"), postgres.ParamSSLMode: "disable",
	}}, env("PG_PASSWORD", "queravue"))
	writeScenario(t, e, conn)
}

func TestIntegrationExecuteSQLite(t *testing.T) {
	e := sqlite.New()
	conn := connectLive(t, e, engine.Config{EngineID: "sqlite", Params: map[string]string{
		sqlite.ParamPath: filepath.Join(t.TempDir(), "mcp.db"), sqlite.ParamCreateIfMissing: "true",
	}}, "")
	writeScenario(t, e, conn)
}
