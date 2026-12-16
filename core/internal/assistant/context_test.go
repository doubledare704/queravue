package assistant

import (
	"context"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/doubledare704/queravue/core/internal/connections"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/secrets"
)

func cols(names ...string) []Column {
	out := []Column{{Name: "id", Type: "bigint", PK: true}}
	for _, n := range names {
		out = append(out, Column{Name: n, Type: "text"})
	}
	return out
}

func fixture500() Catalog {
	cat := Catalog{Dialect: "postgres", DefaultSchema: "public", Tables: []Table{
		{Schema: "public", Name: "orders", Columns: cols("customer_id", "total"), ForeignKeys: []ForeignKey{{Columns: []string{"customer_id"}, RefTable: "customers", RefColumns: []string{"id"}}}, Recent: 2},
		{Schema: "public", Name: "customers", Columns: cols("name", "email"), Recent: 2},
		{Schema: "public", Name: "order_items", Columns: cols("order_id", "product_id"), ForeignKeys: []ForeignKey{{Columns: []string{"order_id"}, RefTable: "orders", RefColumns: []string{"id"}}}, Recent: 2},
		{Schema: "public", Name: "products", Columns: cols("title"), Recent: 2},
		{Schema: "public", Name: "audit_log", Columns: cols("event"), Recent: 0},
	}}
	for i := range 495 {
		cat.Tables = append(cat.Tables, Table{Schema: "public", Name: fmt.Sprintf("aux_%03d", i), Recent: 2,
			Columns: cols("a", "b", "c", "d", "e", "f", "g", "h", "i", "j")})
	}
	return cat
}

func TestRankPutsMentionedThenNeighboursThenRecent(t *testing.T) {
	cat := fixture500()
	order := rank(cat.Tables, Words("total of orders per customer"), Words(""))
	var got []string
	for _, i := range order[:5] {
		got = append(got, cat.Tables[i].Name)
	}
	slices.Sort(got[:2])
	if !slices.Equal(got[:2], []string{"customers", "orders"}) || got[2] != "order_items" || got[3] != "audit_log" {
		t.Fatalf("top = %v, want orders, customers, order_items, audit_log first", got)
	}
}

func TestRankQueryReferenceBeatsPromptMention(t *testing.T) {
	cat := fixture500()
	order := rank(cat.Tables, Words("customers"), Words("SELECT * FROM public.products"))
	if cat.Tables[order[0]].Name != "products" {
		t.Fatalf("first = %s, want products", cat.Tables[order[0]].Name)
	}
}

func TestSchemaBlockStaysWithinBudget(t *testing.T) {
	cat := fixture500()
	for _, budget := range []int{150, 1000, SchemaTokenBudget} {
		text, included := schemaBlock(cat, Words("orders"), Words(""), budget)
		if got := EstimateTokens(text); got > budget {
			t.Errorf("budget %d: schema is %d tokens", budget, got)
		}
		if !slices.Contains(included, "orders") {
			t.Errorf("budget %d: orders missing from %v", budget, included)
		}
	}
	all, _ := schemaBlock(cat, Words("orders"), Words(""), 1<<30)
	small, _ := schemaBlock(cat, Words("orders"), Words(""), SchemaTokenBudget)
	if len(small) >= len(all) {
		t.Errorf("500 tables should not fit the budget: %d vs %d", len(small), len(all))
	}
}

func TestSchemaBlockIsStableForPromptCaching(t *testing.T) {
	cat := fixture500()
	q := Question{Task: queravuev1.AssistantTask_ASSISTANT_TASK_GENERATE_QUERY, Prompt: "orders per customer"}
	first := Build(cat, q, Scrubber{}).Prompt.Schema
	slices.Reverse(cat.Tables)
	second := Build(cat, q, Scrubber{}).Prompt.Schema
	q.Prompt = "customers with orders"
	third := Build(cat, q, Scrubber{}).Prompt.Schema
	if first != second || first != third {
		t.Fatal("same selected tables must render identically")
	}
}

func TestBuildStaysWithin50ms(t *testing.T) {
	cat := fixture500()
	q := Question{Task: queravuev1.AssistantTask_ASSISTANT_TASK_FIX_ERROR, Prompt: "orders", Query: "SELECT * FROM orders", Error: "boom"}
	best := time.Hour
	for range 5 {
		began := time.Now()
		Build(cat, q, Scrubber{})
		best = min(best, time.Since(began))
	}
	if best > 50*time.Millisecond {
		t.Fatalf("Build took %v", best)
	}
}

func TestBuildSectionsMatchWhatIsSent(t *testing.T) {
	q := Question{Task: queravuev1.AssistantTask_ASSISTANT_TASK_OPTIMIZE, Prompt: "faster", Query: "SELECT 1", Error: "", Plan: &queravuev1.Plan{
		Root: &queravuev1.PlanNode{Label: "Seq Scan", Object: "orders", Children: []*queravuev1.PlanNode{{Label: "Hash"}}},
	}}
	c := Build(fixture500(), q, Scrubber{})
	var titles []string
	var all strings.Builder
	for _, s := range c.Sections {
		titles = append(titles, s.Title)
		all.WriteString(s.Text)
	}
	if !slices.Equal(titles, []string{"Instructions", "Schema", "Task", "Question", "Query", "Plan"}) {
		t.Fatalf("sections = %v", titles)
	}
	for _, part := range []string{c.Prompt.System, c.Prompt.Schema, "Seq Scan on orders", "  Hash"} {
		if !strings.Contains(all.String(), part) {
			t.Errorf("sections lack %q", part)
		}
	}
}

func TestProviderRequestBodyHoldsNoHostUserOrRowValues(t *testing.T) {
	const host, user, pass = "db.corp.internal", "svc_reporting", "hunter2-pw"
	var body string
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b, _ := io.ReadAll(r.Body)
		body = string(b)
		chatStream(w, "stop", `{"sql":"SELECT 1","explanation":"x","notes":""}`)
	}))
	defer srv.Close()
	reg := NewRegistry(t.TempDir(), secrets.NewMemory(), srv.Client())
	cfg, err := reg.Save(Config{Name: "p", Kind: KindOpenAICompatible, BaseURL: srv.URL, Model: "m"}, nil, false)
	if err != nil {
		t.Fatal(err)
	}
	provider, err := reg.Provider(cfg.ID)
	if err != nil {
		t.Fatal(err)
	}

	conn := connections.Connection{Params: map[string]string{"host": host, "user": user, "password": pass, "database": "shop"}}
	cat := fixture500()
	cat.Tables[1].Name = "customers"
	q := Question{
		Task:   queravuev1.AssistantTask_ASSISTANT_TASK_FIX_ERROR,
		Prompt: "fix it",
		Query:  "SELECT * FROM customers -- connect " + user + "@" + host,
		Error:  fmt.Sprintf("dial tcp 10.1.2.3:5432: connect to %s as %s failed: password=%s postgres://%s:%s@%s/shop", host, user, pass, user, pass, host),
		Plan: &queravuev1.Plan{Root: &queravuev1.PlanNode{Label: "Seq Scan", Object: "customers", Details: []*queravuev1.StatEntry{
			{Key: "host", Value: host},
		}}},
	}
	built := Build(cat, q, ScrubberFor(conn))
	if _, err := provider.Generate(context.Background(), built.Prompt, func(string) {}); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(body, "customers") {
		t.Fatalf("request lacks schema: %s", body)
	}
	for _, canary := range []string{host, user, pass, "10.1.2.3", "postgres://"} {
		if strings.Contains(body, canary) {
			t.Errorf("request body leaks %q", canary)
		}
	}
	var decoded map[string]any
	if err := json.Unmarshal([]byte(body), &decoded); err != nil {
		t.Fatal(err)
	}
}
