//go:build integration

package main

import (
	"context"
	"encoding/json"
	"net"
	"os"
	"os/exec"
	"slices"
	"strings"
	"testing"
	"time"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const workloadDir = "../../../dev/workload"

type plantedExpectation struct {
	Match   string `json:"match"`
	Culprit string `json:"culprit"`
	Finding string `json:"finding"`
}

func loadPlanted(t *testing.T, engineID string) map[string]plantedExpectation {
	t.Helper()
	data, err := os.ReadFile(workloadDir + "/planted.json")
	if err != nil {
		t.Fatal(err)
	}
	var all map[string]map[string]plantedExpectation
	if err := json.Unmarshal(data, &all); err != nil {
		t.Fatal(err)
	}
	return all[engineID]
}

func runWorkloadOnce(t *testing.T, engineID string) {
	t.Helper()
	cmd := exec.Command("go", "run", ".", "-engine", engineID, "-once")
	cmd.Dir = workloadDir
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("workload %s: %v\n%s", engineID, err, out)
	}
}

func workloadTarget(engineID string) monitorTarget {
	switch engineID {
	case "mysql":
		target := monitorSQLTarget("mysql", "MYSQL", "3306", "queravue", "queravue", "queravue")
		target.params["tls"] = "disable"
		return target
	case "mssql":
		target := monitorSQLTarget("mssql", "MSSQL", "1433", "queravue", "sa", "")
		target.params["trust_server_certificate"] = "true"
		target.password = getenvOr("MSSQL_SA_PASSWORD", "Queravue_dev1")
		return target
	case "mongodb":
		return monitorTarget{"mongodb", map[string]string{
			"hosts":             net.JoinHostPort(getenvOr("MONGO_HOST", "127.0.0.1"), getenvOr("MONGO_PORT", "27017")),
			"direct_connection": "true",
		}, ""}
	}
	return monitorPostgresTarget()
}

func TestIntegrationWorkloadExit(t *testing.T) {
	for _, tc := range []struct{ engineID, workloadID, database string }{
		{"postgres", "postgres", ""},
		{"mysql", "mysql", "queravue"},
		{"mssql", "mssql", "queravue"},
		{"mongodb", "mongo", "workload"},
	} {
		t.Run(tc.engineID, func(t *testing.T) {
			planted := loadPlanted(t, tc.workloadID)
			runWorkloadOnce(t, tc.workloadID)

			ctx, cancel := context.WithTimeout(t.Context(), 2*time.Minute)
			defer cancel()
			cc, ctx, stop := startCoreRPC(ctx, t, t.TempDir(), "memory")
			defer stop()
			id := workloadTarget(tc.engineID).open(ctx, t, cc)

			listed, err := queravuev1.NewMonitorServiceClient(cc).ListSlowQueries(ctx, &queravuev1.ListSlowQueriesRequest{
				SessionId: id, Sort: queravuev1.SlowQuerySort_SLOW_QUERY_SORT_TOTAL_TIME, Limit: 5,
			})
			if err != nil || listed.GetError() != nil {
				t.Fatalf("slow queries: %v, %v", listed.GetError(), err)
			}
			explainClient := queravuev1.NewExplainServiceClient(cc)
			for name, want := range planted {
				found := findPlanted(listed.GetQueries(), want.Match)
				if found == nil {
					t.Errorf("%s: no top-5 slow query matches %q; top 5 = %v", name, want.Match, listed.GetQueries())
					continue
				}
				resp, err := explainWhenFree(ctx, explainClient, &queravuev1.ExplainRequest{
					SessionId: id, Target: explainTargetOf(tc.engineID, tc.database, found),
					Mode: queravuev1.ExplainMode_EXPLAIN_MODE_ANALYZE,
				})
				if err != nil || resp.GetError() != nil {
					t.Errorf("%s: explain: %v, %v", name, resp.GetError(), err)
					continue
				}
				plan := resp.GetPlan()
				t.Logf("%s %s: findings %s", tc.engineID, name, findingsText(plan))
				assertCulprit(t, name, plan, want)
			}
		})
	}
}

func explainWhenFree(ctx context.Context, client queravuev1.ExplainServiceClient, req *queravuev1.ExplainRequest) (*queravuev1.ExplainResponse, error) {
	for {
		resp, err := client.Explain(ctx, req)
		if status.Code(err) != codes.FailedPrecondition || !strings.Contains(err.Error(), "already running") || ctx.Err() != nil {
			return resp, err
		}
		time.Sleep(500 * time.Millisecond)
	}
}

func findPlanted(queries []*queravuev1.SlowQuery, match string) *queravuev1.SlowQuery {
	needle := strings.ToLower(match)
	for _, q := range queries {
		for _, text := range []string{q.GetSample(), q.GetText()} {
			if strings.Contains(strings.ToLower(strings.Join(strings.Fields(text), " ")), needle) {
				return q
			}
		}
	}
	return nil
}

func explainTargetOf(engineID, database string, found *queravuev1.SlowQuery) *queravuev1.ExplainTarget {
	if engineID == "mongodb" {
		command, body := mongoCommandFromProfilerSample(found.GetSample())
		return &queravuev1.ExplainTarget{Target: &queravuev1.ExplainTarget_Mongo{Mongo: &queravuev1.MongoExplainTarget{
			Database: found.GetDatabase(), Collection: found.GetCollection(), Command: command, BodyJson: body,
		}}}
	}
	text := found.GetSample()
	if text == "" {
		text = found.GetText()
	}
	return &queravuev1.ExplainTarget{Target: &queravuev1.ExplainTarget_Sql{Sql: &queravuev1.SqlExplainTarget{Text: text, Database: database}}}
}

func mongoCommandFromProfilerSample(sample string) (string, string) {
	var command map[string]json.RawMessage
	if err := json.Unmarshal([]byte(sample), &command); err != nil {
		return "", sample
	}
	name := ""
	body := map[string]json.RawMessage{}
	for key, value := range command {
		switch {
		case key == "find" || key == "aggregate" || key == "count" || key == "distinct":
			name = key
		case strings.HasPrefix(key, "$"), key == "lsid", key == "cursor" && name == "aggregate":
		default:
			body[key] = value
		}
	}
	if name == "aggregate" {
		body["cursor"] = json.RawMessage("{}")
	}
	encoded, _ := json.Marshal(body)
	return name, string(encoded)
}

func findingsText(plan *queravuev1.Plan) string {
	var parts []string
	for _, f := range plan.GetFindings() {
		parts = append(parts, f.GetKind().String()+"@"+f.GetNodeId())
	}
	return strings.Join(parts, " ")
}

func nodeByID(plan *queravuev1.Plan, id string) *queravuev1.PlanNode {
	var walk func(*queravuev1.PlanNode) *queravuev1.PlanNode
	walk = func(n *queravuev1.PlanNode) *queravuev1.PlanNode {
		if n.GetId() == id {
			return n
		}
		for _, child := range n.GetChildren() {
			if found := walk(child); found != nil {
				return found
			}
		}
		return nil
	}
	return walk(plan.GetRoot())
}

func assertCulprit(t *testing.T, name string, plan *queravuev1.Plan, want plantedExpectation) {
	t.Helper()
	var hottest *queravuev1.PlanNode
	for _, f := range plan.GetFindings() {
		if f.GetKind() == queravuev1.PlanFindingKind_PLAN_FINDING_KIND_HOTTEST_NODE {
			hottest = nodeByID(plan, f.GetNodeId())
		}
	}
	if hottest == nil {
		t.Errorf("%s: no HOTTEST_NODE finding; findings: %s", name, findingsText(plan))
		return
	}
	t.Logf("%s: hottest %s (%s)", name, hottest.GetLabel(), hottest.GetOperation())
	if got := strings.TrimPrefix(hottest.GetOperation().String(), "PLAN_OPERATION_"); !slices.Contains(strings.Split(want.Culprit, "|"), got) {
		t.Errorf("%s: hottest node is %s (%s), want one of %s", name, hottest.GetLabel(), got, want.Culprit)
	}
	if want.Finding == "" {
		return
	}
	for _, f := range plan.GetFindings() {
		if f.GetKind().String() == "PLAN_FINDING_KIND_"+want.Finding {
			return
		}
	}
	t.Errorf("%s: no %s finding; findings: %s", name, want.Finding, findingsText(plan))
}
