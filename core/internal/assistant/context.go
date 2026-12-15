package assistant

import (
	"strings"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const maxFreeTextBytes = 32 << 10

const systemPrompt = `You are the assistant inside a database client. You see schema metadata, the user's query, an error message or a query plan, and never row data.
Answer with JSON: "sql" is the statement or query to propose (empty if none), "explanation" is short prose, "notes" lists assumptions or caveats (empty if none).
Use only tables and columns listed in the schema. Write one statement in the dialect named in the schema section. Never invent data. If the schema lacks what you need, say so in "notes".`

var taskInstruction = map[queravuev1.AssistantTask]string{
	queravuev1.AssistantTask_ASSISTANT_TASK_GENERATE_QUERY: "Write a query that does what the question asks.",
	queravuev1.AssistantTask_ASSISTANT_TASK_EXPLAIN:        "Explain what the query does and, if a plan is given, how it runs.",
	queravuev1.AssistantTask_ASSISTANT_TASK_OPTIMIZE:       "Propose a faster equivalent of the query. Use the plan if given. Keep its result the same.",
	queravuev1.AssistantTask_ASSISTANT_TASK_FIX_ERROR:      "Fix the query so that the error no longer occurs. Change as little as possible.",
}

// Question is what the user asked, with the editor's context.
type Question struct {
	Task   queravuev1.AssistantTask
	Prompt string
	Query  string
	Error  string
	Plan   *queravuev1.Plan
}

// Section is one titled part of the text sent to the provider.
type Section struct{ Title, Text string }

// Context is exactly what one request sends.
type Context struct {
	Prompt          Prompt
	Sections        []Section
	Tables          []string
	EstimatedTokens int
}

// Valid reports whether the task is one the assistant knows.
func Valid(task queravuev1.AssistantTask) bool {
	_, ok := taskInstruction[task]
	return ok
}

func clip(text string) string {
	if len(text) > maxFreeTextBytes {
		return text[:maxFreeTextBytes]
	}
	return text
}

// Build assembles the provider prompt from schema metadata and the question.
// It takes no row data, so none can reach the prompt.
func Build(cat Catalog, q Question, s Scrubber) Context {
	query := s.Query(clip(q.Query))
	schema, included := schemaBlock(cat, Words(q.Prompt), Words(query), SchemaTokenBudget)
	header := "Dialect: " + cat.Dialect + "\n"
	if schema == "" {
		schema = "(no schema is loaded)\n"
	}

	user := []Section{{"Task", taskInstruction[q.Task]}}
	add := func(title, text string) {
		if strings.TrimSpace(text) != "" {
			user = append(user, Section{title, text})
		}
	}
	add("Question", s.Query(clip(q.Prompt)))
	add("Query", query)
	add("Error", s.Message(clip(q.Error)))
	add("Plan", clip(renderPlan(q.Plan, s)))

	var userText strings.Builder
	for _, sec := range user {
		userText.WriteString("## " + sec.Title + "\n" + sec.Text + "\n\n")
	}
	p := Prompt{System: systemPrompt, Schema: header + schema, User: strings.TrimSpace(userText.String())}
	sections := append([]Section{{"Instructions", p.System}, {"Schema", p.Schema}}, user...)
	return Context{
		Prompt:          p,
		Sections:        sections,
		Tables:          included,
		EstimatedTokens: EstimateTokens(p.System) + EstimateTokens(p.Schema) + EstimateTokens(p.User),
	}
}
