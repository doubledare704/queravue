//go:build quality

package assistant

import (
	"context"
	"encoding/json"
	"net/http"
	"os"
	"slices"
	"strings"
	"testing"
	"time"

	"github.com/jackc/pgx/v5"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Run with: go test -tags quality -run TestQuality -v ./internal/assistant
// Needs the seeded docker PostgreSQL. OLLAMA_MODEL and/or ANTHROPIC_API_KEY pick the providers; docs/perf/iteration-18.md has the results.

type qualityCase struct {
	ID       string `json:"id"`
	Task     string `json:"task"`
	Question string `json:"question"`
	Query    string `json:"query"`
	Error    string `json:"error"`
	Expected string `json:"expected"`
	Ordered  bool   `json:"ordered"`
}

func loadCorpus(t *testing.T) []qualityCase {
	t.Helper()
	raw, err := os.ReadFile("testdata/quality/corpus.json")
	if err != nil {
		t.Fatal(err)
	}
	var cases []qualityCase
	if err := json.Unmarshal(raw, &cases); err != nil {
		t.Fatal(err)
	}
	return cases
}

func env(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

func qualityConn(t *testing.T) *pgx.Conn {
	t.Helper()
	dsn := "postgres://" + env("PG_USER", "queravue") + ":" + env("PG_PASSWORD", "queravue") + "@" + env("PG_HOST", "127.0.0.1") + ":" + env("PG_PORT", "5432") + "/" + env("PG_DB", "queravue") + "?sslmode=disable"
	conn, err := pgx.Connect(t.Context(), dsn)
	if err != nil {
		t.Fatalf("connect (docker compose -f dev/docker-compose.yml up -d --wait): %v", err)
	}
	t.Cleanup(func() { _ = conn.Close(context.Background()) })
	return conn
}

const columnsQuery = `
SELECT c.relname, c.relkind = 'r', a.attname, format_type(a.atttypid, a.atttypmod),
       EXISTS (SELECT 1 FROM pg_index i WHERE i.indrelid = c.oid AND i.indisprimary AND a.attnum = ANY (i.indkey))
FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace JOIN pg_attribute a ON a.attrelid = c.oid
WHERE n.nspname = 'public' AND c.relkind IN ('r', 'v', 'm') AND a.attnum > 0 AND NOT a.attisdropped
ORDER BY c.relname, a.attnum`

const foreignKeysQuery = `
SELECT c.relname, rc.relname,
  (SELECT array_agg(a.attname ORDER BY k.ord) FROM unnest(con.conkey) WITH ORDINALITY k(attnum, ord) JOIN pg_attribute a ON a.attrelid = con.conrelid AND a.attnum = k.attnum),
  (SELECT array_agg(a.attname ORDER BY k.ord) FROM unnest(con.confkey) WITH ORDINALITY k(attnum, ord) JOIN pg_attribute a ON a.attrelid = con.confrelid AND a.attnum = k.attnum)
FROM pg_constraint con JOIN pg_class c ON c.oid = con.conrelid JOIN pg_class rc ON rc.oid = con.confrelid JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE con.contype = 'f' AND n.nspname = 'public'`

func seededCatalog(t *testing.T, conn *pgx.Conn) Catalog {
	t.Helper()
	cat := Catalog{Dialect: "postgres", DefaultSchema: "public"}
	index := map[string]int{}
	rows, err := conn.Query(t.Context(), columnsQuery)
	if err != nil {
		t.Fatal(err)
	}
	for rows.Next() {
		var table, name, typ string
		var isTable, pk bool
		if err := rows.Scan(&table, &isTable, &name, &typ, &pk); err != nil {
			t.Fatal(err)
		}
		i, ok := index[table]
		if !ok {
			i = len(cat.Tables)
			index[table] = i
			cat.Tables = append(cat.Tables, Table{Schema: "public", Name: table, View: !isTable, Recent: 2})
		}
		cat.Tables[i].Columns = append(cat.Tables[i].Columns, Column{Name: name, Type: typ, PK: pk})
	}
	rows.Close()
	rows, err = conn.Query(t.Context(), foreignKeysQuery)
	if err != nil {
		t.Fatal(err)
	}
	for rows.Next() {
		var table, ref string
		var cols, refCols []string
		if err := rows.Scan(&table, &ref, &cols, &refCols); err != nil {
			t.Fatal(err)
		}
		cat.Tables[index[table]].ForeignKeys = append(cat.Tables[index[table]].ForeignKeys, ForeignKey{Columns: cols, RefTable: ref, RefColumns: refCols})
	}
	rows.Close()
	if len(cat.Tables) < 8 {
		t.Fatalf("seeded schema has %d tables (dev/seed/postgres/01_schema.sql)", len(cat.Tables))
	}
	return cat
}

// resultRows runs one read statement and returns each row as text, so column names and types do not matter.
func resultRows(ctx context.Context, conn *pgx.Conn, sql string) ([]string, error) {
	sql = strings.TrimRight(strings.TrimSpace(sql), "; \n")
	tx, err := conn.BeginTx(ctx, pgx.TxOptions{AccessMode: pgx.ReadOnly})
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback(context.WithoutCancel(ctx)) }()
	if _, err := tx.Exec(ctx, "SET LOCAL statement_timeout = '10s'"); err != nil {
		return nil, err
	}
	rows, err := tx.Query(ctx, "SELECT q::text FROM ("+sql+"\n) q")
	if err != nil {
		return nil, err
	}
	defer rows.Close()
	var out []string
	for rows.Next() {
		var row string
		if err := rows.Scan(&row); err != nil {
			return nil, err
		}
		out = append(out, row)
	}
	return out, rows.Err()
}

func TestQualityCorpusIsExecutable(t *testing.T) {
	conn := qualityConn(t)
	for _, c := range loadCorpus(t) {
		if rows, err := resultRows(t.Context(), conn, c.Expected); err != nil || len(rows) == 0 {
			t.Errorf("%s: expected SQL gives %d rows, %v", c.ID, len(rows), err)
		}
	}
}

type qualityProvider struct {
	name string
	p    Provider
}

func qualityProviders() []qualityProvider {
	var out []qualityProvider
	if model := os.Getenv("OLLAMA_MODEL"); model != "" {
		out = append(out, qualityProvider{"ollama:" + model, newOpenAI(Config{Kind: KindOllama, Model: model}, "", http.DefaultClient)})
	}
	if key := os.Getenv("ANTHROPIC_API_KEY"); key != "" {
		out = append(out, qualityProvider{"anthropic", newAnthropic(Config{Kind: KindAnthropic, Model: os.Getenv("ANTHROPIC_MODEL")}, key)})
	}
	return out
}

func sameRows(want, got []string, ordered bool) bool {
	if !ordered {
		want, got = slices.Sorted(slices.Values(want)), slices.Sorted(slices.Values(got))
	}
	return slices.Equal(want, got)
}

func TestQuality(t *testing.T) {
	providers := qualityProviders()
	if len(providers) == 0 {
		t.Skip("set OLLAMA_MODEL (a running Ollama) or ANTHROPIC_API_KEY")
	}
	conn := qualityConn(t)
	cat := seededCatalog(t, conn)
	cases := loadCorpus(t)
	for _, prov := range providers {
		var executable, correct int
		var firstTokens []time.Duration
		for _, c := range cases {
			task := queravuev1.AssistantTask_ASSISTANT_TASK_GENERATE_QUERY
			if c.Task == "fix" {
				task = queravuev1.AssistantTask_ASSISTANT_TASK_FIX_ERROR
			}
			built := Build(cat, Question{Task: task, Prompt: c.Question, Query: c.Query, Error: c.Error}, Scrubber{})
			ctx, cancel := context.WithTimeout(t.Context(), 120*time.Second)
			res, err := prov.p.Generate(ctx, built.Prompt, func(string) {})
			cancel()
			if err != nil {
				t.Logf("%s %-22s generate failed: %v", prov.name, c.ID, err)
				continue
			}
			firstTokens = append(firstTokens, time.Duration(res.Usage.FirstTokenMillis)*time.Millisecond)
			want, err := resultRows(t.Context(), conn, c.Expected)
			if err != nil {
				t.Fatalf("%s: expected SQL: %v", c.ID, err)
			}
			got, err := resultRows(t.Context(), conn, res.Reply.SQL)
			verdict := "wrong result"
			switch {
			case err != nil:
				verdict = "not executable: " + err.Error()
			case sameRows(want, got, c.Ordered):
				verdict = "correct"
				executable++
				correct++
			default:
				executable++
			}
			t.Logf("%s %-22s first token %4d ms | %s | %s", prov.name, c.ID, res.Usage.FirstTokenMillis, verdict, strings.Join(strings.Fields(res.Reply.SQL), " "))
		}
		slices.Sort(firstTokens)
		if len(firstTokens) == 0 {
			t.Errorf("%s: no request succeeded", prov.name)
			continue
		}
		t.Logf("%s: executable %d/%d, correct result %d/%d, time to first token p50 %v, max %v", prov.name, executable, len(cases), correct, len(cases), firstTokens[len(firstTokens)/2], firstTokens[len(firstTokens)-1])
	}
}
