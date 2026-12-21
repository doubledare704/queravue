package mcp

import (
	"context"
	"encoding/json"
	"slices"
	"strings"
	"testing"
	"time"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/history"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

func TestMcpToolsExcludeRbac(t *testing.T) {
	b := &fakeBackend{
		recs:  []connections.Connection{record("c1", "postgres", rw, false)},
		conns: map[string]engineConn{"c1": &sqlConn{}},
	}
	cases := []struct {
		name      string
		approvals *Approvals
		want      []string
	}{
		{"read tools only", nil, []string{"describe_schema", "explain_query", "list_connections", "run_query"}},
		{"with execute", NewApprovals(ApprovalsConfig{}), []string{"describe_schema", "execute", "explain_query", "list_connections", "run_query"}},
	}
	forbidden := []string{"rbac", "role", "grant", "revoke", "principal", "password", "user_manager"}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if tc.approvals != nil {
				t.Cleanup(tc.approvals.Close)
			}
			session := connect(t, NewServer(Config{Backend: b, Approvals: tc.approvals}), "rbac-check")
			res, err := session.ListTools(t.Context(), &mcpsdk.ListToolsParams{})
			if err != nil {
				t.Fatal(err)
			}
			var got []string
			for _, tool := range res.Tools {
				got = append(got, tool.Name)
				combined := strings.ToLower(tool.Name + " " + tool.Description)
				for _, word := range forbidden {
					if strings.Contains(combined, word) {
						t.Errorf("tool %q mentions %q in %q", tool.Name, word, tool.Description)
					}
				}
			}
			slices.Sort(got)
			if !slices.Equal(got, tc.want) {
				t.Fatalf("tools = %v, want %v", got, tc.want)
			}
		})
	}
}

func TestMcpExecuteRefusesRbacSQL(t *testing.T) {
	const pw = "mcp-Canary-Pw-3z8q"
	cases := []struct {
		name    string
		dialect sqlsplit.Dialect
		sql     string
	}{
		{"pg create user", sqlsplit.Postgres, "CREATE USER alice WITH PASSWORD '" + pw + "'"},
		{"pg alter user", sqlsplit.Postgres, "ALTER USER alice WITH PASSWORD '" + pw + "'"},
		{"pg drop user", sqlsplit.Postgres, "DROP USER alice"},
		{"pg create role", sqlsplit.Postgres, "CREATE ROLE readers"},
		{"pg alter role", sqlsplit.Postgres, "ALTER ROLE readers NOLOGIN"},
		{"pg drop role", sqlsplit.Postgres, "DROP ROLE readers"},
		{"pg grant", sqlsplit.Postgres, "GRANT SELECT ON orders TO alice"},
		{"pg revoke", sqlsplit.Postgres, "REVOKE SELECT ON orders FROM alice"},
		{"pg comment prefix", sqlsplit.Postgres, "/* hi */ GRANT ALL ON orders TO alice"},
		{"pg line comment prefix", sqlsplit.Postgres, "-- hi\nDROP ROLE readers"},
		{"mysql create or replace user", sqlsplit.MySQL, "CREATE OR REPLACE USER 'alice'@'%' IDENTIFIED BY '" + pw + "'"},
		{"mysql create or replace role", sqlsplit.MySQL, "CREATE OR REPLACE ROLE 'readers'"},
		{"mysql set password", sqlsplit.MySQL, "SET PASSWORD FOR 'alice'@'%' = '" + pw + "'"},
		{"mysql rename user", sqlsplit.MySQL, "RENAME USER 'alice'@'%' TO 'bob'@'%'"},
		{"mysql set default role", sqlsplit.MySQL, "SET DEFAULT ROLE ALL TO 'alice'@'%'"},
		{"mysql hash comment", sqlsplit.MySQL, "# hi\nCREATE USER 'alice'@'%'"},
		{"mysql executable comment on write", sqlsplit.MySQL, "INSERT INTO t VALUES (1) /*!50000 ; GRANT ALL ON *.* TO 'alice'@'%' */"},
		{"mysql mariadb executable comment on write", sqlsplit.MySQL, "/*M!50000 */ INSERT INTO t VALUES (1)"},
		{"mssql grant", sqlsplit.MSSQL, "GRANT SELECT ON orders TO alice"},
		{"mssql drop role", sqlsplit.MSSQL, "DROP ROLE readers"},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			engineID := "postgres"
			if tc.dialect == sqlsplit.MSSQL {
				engineID = "mssql"
			}
			conn := &sqlConn{dialect: sqldialect.For(tc.dialect)}
			b := &fakeBackend{
				recs:  []connections.Connection{record("c1", engineID, rw, false)},
				conns: map[string]engineConn{"c1": conn},
			}
			store, err := history.NewStore(":memory:", 0, nil)
			if err != nil {
				t.Fatal(err)
			}
			t.Cleanup(func() { _ = store.Close() })
			approvals := NewApprovals(ApprovalsConfig{})
			t.Cleanup(approvals.Close)
			events, stop := approvals.Watch()
			t.Cleanup(stop)
			audit := &bytesBuffer{}
			session := connect(t, NewServer(Config{Backend: b, Audit: audit, History: store, Approvals: approvals}), "rbac-guard")

			callCtx, cancel := context.WithTimeout(t.Context(), 2*time.Second)
			defer cancel()
			res, err := session.CallTool(callCtx, &mcpsdk.CallToolParams{
				Name:      "execute",
				Arguments: map[string]any{"connection": "c1", "sql": tc.sql},
			})
			if err != nil {
				t.Fatal(err)
			}
			if got := errorKind(res); got != "ACCESS_DENIED" {
				t.Fatalf("kind = %q (%s), want ACCESS_DENIED", got, text(res))
			}
			if ran := conn.executions(); len(ran) != 0 {
				t.Fatalf("statement ran: %v", ran)
			}
			select {
			case ev := <-events:
				t.Fatalf("refused RBAC statement entered approval queue: %+v", ev)
			default:
			}
			if strings.Contains(audit.String(), pw) {
				t.Fatalf("audit leaked password: %s", audit.String())
			}
			var line auditLine
			if err := json.Unmarshal([]byte(strings.TrimSpace(audit.String())), &line); err != nil {
				t.Fatalf("audit json: %v (%s)", err, audit.String())
			}
			if line.Classification != "rbac" || line.ErrorKind != "ACCESS_DENIED" {
				t.Errorf("audit line = %+v", line)
			}
			entries, _, err := store.List(context.Background(), "", "", 10, 0)
			if err != nil || len(entries) != 0 {
				t.Errorf("history should stay empty for refused RBAC statements: %+v %v", entries, err)
			}
		})
	}

	for _, stmt := range []string{"/*!50000 GRANT ALL ON *.* TO 'alice'@'%' */", "/*M! CREATE USER 'alice'@'%' */"} {
		conn := &sqlConn{dialect: sqldialect.For(sqlsplit.MySQL)}
		b := &fakeBackend{recs: []connections.Connection{record("c1", "postgres", rw, false)}, conns: map[string]engineConn{"c1": conn}}
		approvals := NewApprovals(ApprovalsConfig{})
		t.Cleanup(approvals.Close)
		_, stop := approvals.Watch()
		t.Cleanup(stop)
		session := connect(t, NewServer(Config{Backend: b, Approvals: approvals}), "rbac-guard")
		res, err := session.CallTool(t.Context(), &mcpsdk.CallToolParams{Name: "execute", Arguments: map[string]any{"connection": "c1", "sql": stmt}})
		if err != nil {
			t.Fatal(err)
		}
		if !res.IsError || len(conn.executions()) != 0 {
			t.Errorf("%q was not refused: %s (ran %v)", stmt, text(res), conn.executions())
		}
	}

	allowed := []string{
		"INSERT INTO users (name) VALUES ('alice')",
		"CREATE TABLE roles (id int)",
		"DROP TABLE users",
		"SET search_path = public",
	}
	for _, stmt := range allowed {
		if refusal := rbacSQLRefusal(sqlsplit.Postgres, stmt); refusal != "" {
			t.Errorf("%q unexpectedly refused: %s", stmt, refusal)
		}
	}
}

func TestMcpRefusesMongoRbacCommands(t *testing.T) {
	cmds := []string{
		"createUser",
		"updateUser",
		"dropUser",
		"createRole",
		"updateRole",
		"dropRole",
		"grantRolesToUser",
		"grantRolesToRole",
		"revokeRolesFromUser",
		"revokeRolesFromRole",
		"grantPrivilegesToRole",
		"revokePrivilegesFromRole",
		"dropAllUsersFromDatabase",
		"dropAllRolesFromDatabase",
	}
	conn := &docConn{}
	b := &fakeBackend{
		recs:  []connections.Connection{record("m1", "mongo", rw, false)},
		conns: map[string]engineConn{"m1": conn},
	}
	approvals := NewApprovals(ApprovalsConfig{})
	t.Cleanup(approvals.Close)
	_, stop := approvals.Watch()
	t.Cleanup(stop)
	audit := &bytesBuffer{}
	session := connect(t, NewServer(Config{Backend: b, Audit: audit, Approvals: approvals}), "mongo-rbac-guard")

	for _, cmd := range cmds {
		for _, tool := range []string{"run_query", "explain_query"} {
			res, err := session.CallTool(t.Context(), &mcpsdk.CallToolParams{
				Name:      tool,
				Arguments: map[string]any{"connection": "m1", "collection": "users", "command": cmd},
			})
			if err != nil {
				t.Fatal(err)
			}
			if got := errorKind(res); got != "INVALID_ARGUMENTS" {
				t.Errorf("%s %s: kind = %q, want INVALID_ARGUMENTS", tool, cmd, got)
			}
		}
		res, err := session.CallTool(t.Context(), &mcpsdk.CallToolParams{
			Name:      "execute",
			Arguments: map[string]any{"connection": "m1", "sql": cmd},
		})
		if err != nil {
			t.Fatal(err)
		}
		if got := errorKind(res); got != "INVALID_ARGUMENTS" {
			t.Errorf("execute %s: kind = %q, want INVALID_ARGUMENTS", cmd, got)
		}
	}
	if n := len(conn.opened()); n != 0 {
		t.Fatalf("%d cursors opened for Mongo RBAC commands", n)
	}
}
