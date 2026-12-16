//go:build integration

package main

import (
	"context"
	"encoding/json"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"
	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"
	"google.golang.org/grpc"
	"google.golang.org/grpc/credentials/insecure"
	"google.golang.org/grpc/metadata"

	"github.com/doubledare704/queravue/core/internal/agent"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const (
	perfQuery      = "SELECT g AS id, md5(g::text) AS hash, (g * 1.5)::numeric(10,2) AS amount, now() AS at FROM generate_series(1, 1000) g"
	perfIterations = 300
	perfIdle       = 30 * time.Second
)

func rssMiB(t *testing.T, pid int) float64 {
	t.Helper()
	out, err := exec.Command("ps", "-o", "rss=", "-p", strconv.Itoa(pid)).Output()
	if err != nil {
		t.Fatalf("ps %d: %v", pid, err)
	}
	kib, err := strconv.Atoi(strings.TrimSpace(string(out)))
	if err != nil || kib <= 0 {
		t.Fatalf("rss of %d: %q", pid, out)
	}
	return float64(kib) / 1024
}

func quantiles(took []time.Duration) (p50, p95 time.Duration) {
	slices.Sort(took)
	return took[len(took)/2], took[len(took)*95/100]
}

// Method and results: docs/perf/iteration-18.md. Needs the 500-table seed (make perf-mcp).
func TestIntegrationPerfMcpBridge(t *testing.T) {
	if os.Getenv("MCP_PERF") == "" {
		t.Skip("MCP_PERF=1 runs the agent and bridge measurement")
	}
	dir, err := os.MkdirTemp("", "qv")
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = os.RemoveAll(dir) })
	bin := filepath.Join(dir, "queravued")
	build := exec.Command("go", "build", "-trimpath", "-ldflags", "-s -w", "-o", bin, ".")
	build.Env = append(os.Environ(), "CGO_ENABLED=0")
	if out, err := build.CombinedOutput(); err != nil {
		t.Fatalf("build: %v\n%s", err, out)
	}
	state := filepath.Join(dir, "s")
	h := &agentHarness{t: t, bin: bin, state: state, dirs: agent.NewDirs(state, "")}
	cfgDir := filepath.Join(state, "cfg")
	if err := os.MkdirAll(cfgDir, 0o700); err != nil {
		t.Fatal(err)
	}
	agentCmd := h.start()
	agentPID := agentCmd.Process.Pid

	time.Sleep(5 * time.Second)
	t.Logf("agent idle 5 s, no connection, no client: %.1f MiB", rssMiB(t, agentPID))
	time.Sleep(perfIdle - 5*time.Second)
	idleBare := rssMiB(t, agentPID)
	t.Logf("agent idle %v, no connection, no client: %.1f MiB", perfIdle, idleBare)

	desc, err := agent.ReadDescriptor(h.dirs)
	if err != nil {
		t.Fatal(err)
	}
	token, err := agent.ReadToken(h.dirs)
	if err != nil {
		t.Fatal(err)
	}
	cc, err := grpc.NewClient("unix://"+desc.Socket, grpc.WithTransportCredentials(insecure.NewCredentials()))
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { _ = cc.Close() })
	rpcCtx := metadata.AppendToOutgoingContext(t.Context(), "authorization", "Bearer "+token)
	password := getenvOr("PG_PASSWORD", "queravue")
	pgParams := map[string]string{
		"host": getenvOr("PG_HOST", "127.0.0.1"), "port": getenvOr("PG_PORT", "5432"),
		"user": getenvOr("PG_USER", "queravue"), "database": getenvOr("PG_DB", "queravue"), "sslmode": "disable",
	}
	if _, err := queravuev1.NewConnectionServiceClient(cc).CreateConnection(rpcCtx, &queravuev1.CreateConnectionRequest{
		Connection: &queravuev1.Connection{Name: "dev", EngineId: "postgres", Params: pgParams, McpAccess: queravuev1.McpAccess_MCP_ACCESS_READ}, Password: &password,
	}); err != nil {
		t.Fatalf("create connection: %v", err)
	}
	time.Sleep(perfIdle)
	idleWithConnection := rssMiB(t, agentPID)
	t.Logf("agent idle %v, one saved connection, no client: %.1f MiB", perfIdle, idleWithConnection)

	cmd := exec.Command(bin, "mcp", "--state-dir", state, "--config-dir", cfgDir, "--secrets", "memory")
	client := mcpsdk.NewClient(&mcpsdk.Implementation{Name: "mcp-perf", Version: "1"}, nil)
	connectCtx, cancelConnect := context.WithTimeout(t.Context(), 30*time.Second)
	defer cancelConnect()
	session, err := client.Connect(connectCtx, &mcpsdk.CommandTransport{Command: cmd}, nil)
	if err != nil {
		t.Fatalf("connect through queravued mcp: %v", err)
	}
	defer func() { _ = session.Close() }()
	if _, err := session.ListTools(connectCtx, nil); err != nil {
		t.Fatal(err)
	}
	time.Sleep(perfIdle)
	idleWithClient := rssMiB(t, agentPID)
	t.Logf("agent idle %v, one idle MCP client attached (initialized, tools/list, nothing since): %.1f MiB (%+.1f MiB)", perfIdle, idleWithClient, idleWithClient-idleWithConnection)
	t.Logf("bridge process `queravued mcp` idle: %.1f MiB", rssMiB(t, cmd.Process.Pid))

	call := func(tool string, args map[string]any) *mcpsdk.CallToolResult {
		ctx, cancel := context.WithTimeout(t.Context(), 30*time.Second)
		defer cancel()
		res, err := session.CallTool(ctx, &mcpsdk.CallToolParams{Name: tool, Arguments: args})
		if err != nil || res.IsError {
			t.Fatalf("%s: %v %s", tool, err, toolText(res))
		}
		return res
	}

	pgDSN := "postgres://" + pgParams["user"] + ":" + password + "@" + pgParams["host"] + ":" + pgParams["port"] + "/" + pgParams["database"] + "?sslmode=disable"
	direct, err := pgx.Connect(t.Context(), pgDSN)
	if err != nil {
		t.Fatalf("direct connect: %v", err)
	}
	t.Cleanup(func() { _ = direct.Close(context.Background()) })
	directRun := func() {
		rows, err := direct.Query(t.Context(), perfQuery)
		if err != nil {
			t.Fatal(err)
		}
		n := 0
		for rows.Next() {
			if _, err := rows.Values(); err != nil {
				t.Fatal(err)
			}
			n++
		}
		rows.Close()
		if rows.Err() != nil || n != 1000 {
			t.Fatalf("direct: %d rows, %v", n, rows.Err())
		}
	}
	bridgeRun := func() {
		call("run_query", map[string]any{"connection": "dev", "sql": perfQuery, "limit": 1000})
	}
	runs := func(run func()) (time.Duration, time.Duration) {
		for range 20 {
			run()
		}
		took := make([]time.Duration, perfIterations)
		for i := range took {
			began := time.Now()
			run()
			took[i] = time.Since(began)
		}
		return quantiles(took)
	}
	directP50, directP95 := runs(directRun)
	bridgeP50, bridgeP95 := runs(bridgeRun)
	t.Logf("run_query, 1,000 rows x 4 columns, %d calls: direct pgx p50 %v p95 %v; MCP client -> queravued mcp -> agent p50 %v p95 %v; overhead p50 %v p95 %v",
		perfIterations, directP50, directP95, bridgeP50, bridgeP95, bridgeP50-directP50, bridgeP95-directP95)
	t.Logf("agent after the run_query loop: %.1f MiB (%+.1f MiB over idle with client)", rssMiB(t, agentPID), rssMiB(t, agentPID)-idleWithClient)

	page := func(cursor string) (string, int) {
		args := map[string]any{"connection": "dev", "schema": "large"}
		if cursor != "" {
			args["cursor"] = cursor
		}
		text := toolText(call("describe_schema", args))
		var out struct {
			Tables     []json.RawMessage
			Total      int
			NextCursor string `json:"next_cursor"`
		}
		if err := json.Unmarshal([]byte(text), &out); err != nil {
			t.Fatalf("describe_schema: %v", err)
		}
		if out.Total != 500 || len(out.Tables) == 0 {
			t.Fatalf("describe_schema large: total %d, %d tables (load dev/seed/postgres/large/01_500_tables.sql)", out.Total, len(out.Tables))
		}
		return out.NextCursor, len(text)
	}
	began := time.Now()
	_, firstBytes := page("")
	t.Logf("describe_schema 500 tables, first page, first call after the agent started: %v (%d KiB)", time.Since(began), firstBytes>>10)
	took := make([]time.Duration, 30)
	for i := range took {
		began := time.Now()
		page("")
		took[i] = time.Since(began)
	}
	p50, p95 := quantiles(took)
	t.Logf("describe_schema 500 tables, first page of 100, 30 warm calls: p50 %v p95 %v", p50, p95)
	began = time.Now()
	pages, cursor := 0, ""
	for {
		cursor, _ = page(cursor)
		pages++
		if cursor == "" {
			break
		}
	}
	t.Logf("describe_schema 500 tables, all %d pages: %v", pages, time.Since(began))
	t.Logf("agent at the end of the calls: %.1f MiB", rssMiB(t, agentPID))
	time.Sleep(perfIdle)
	t.Logf("agent %v later, client still attached and idle: %.1f MiB", perfIdle, rssMiB(t, agentPID))
}
