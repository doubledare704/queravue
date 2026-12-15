package mcp

import (
	"context"
	"encoding/json"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/readonly"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

type explainQueryIn = runQueryIn

type explainQueryOut struct {
	Plan     string   `json:"plan" jsonschema:"the engine's estimated plan; the query did not run"`
	Format   string   `json:"format" jsonschema:"json, xml or text"`
	Warnings []string `json:"warnings,omitempty"`
	Cut      bool     `json:"cut,omitempty" jsonschema:"the plan was cut to fit the reply"`
}

func (s *server) explainQuery(ctx context.Context, req *mcpsdk.CallToolRequest, in explainQueryIn) (*mcpsdk.CallToolResult, explainQueryOut, error) {
	c := s.begin("explain_query", req)
	out, terr := s.explainPlan(ctx, c, in)
	return reply(c, out, terr)
}

func (s *server) explainPlan(ctx context.Context, c *call, in explainQueryIn) (explainQueryOut, *toolError) {
	ctx, cancel := context.WithTimeout(ctx, MaxTimeout)
	defer cancel()
	t, terr := s.open(ctx, c, in.Connection, false)
	if terr != nil {
		return explainQueryOut{}, terr
	}
	defer t.close()
	ex, ok := engine.As[engine.Explainer](t.conn)
	if !ok {
		return explainQueryOut{}, invalid("this connection cannot explain statements")
	}
	var req engine.ExplainRequest
	if t.dialect != nil {
		stmt, terr := explainableSQL(t.dialect.Lexer(), in)
		if terr != nil {
			return explainQueryOut{}, terr
		}
		c.statement, c.class = stmt, "read"
		req.SQL = &engine.SQLExplainTarget{Text: stmt, Database: in.Database}
	} else {
		m, terr := mongoBody(in)
		if terr != nil {
			return explainQueryOut{}, terr
		}
		if terr := forbiddenOperator(m.body); terr != nil {
			return explainQueryOut{}, terr
		}
		database, terr := mongoDatabase(t.conn, in.Database)
		if terr != nil {
			return explainQueryOut{}, terr
		}
		body, _ := json.Marshal(m.body)
		c.statement, c.class = mongoText(m), "read"
		req.Mongo = &engine.MongoExplainTarget{Database: database, Collection: m.collection, Command: m.command, BodyJSON: string(body)}
	}
	req.Mode = engine.ExplainEstimate
	plan, err := ex.Explain(ctx, req)
	if err != nil {
		return explainQueryOut{}, s.failure(ctx, "explain", err)
	}
	return planReply(plan), nil
}

func explainableSQL(d sqlsplit.Dialect, in explainQueryIn) (string, *toolError) {
	if in.SQL == "" || in.Collection != "" || in.Command != "" {
		return "", invalid("this connection takes sql")
	}
	stmt, refusal := readonly.Guard(d, in.SQL)
	if refusal != "" {
		return "", refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_NOT_READ_ONLY, refusal, "explain_query takes one read statement.")
	}
	return stmt, nil
}

func planReply(plan engine.Plan) explainQueryOut {
	out := explainQueryOut{Plan: plan.Raw, Format: "text", Warnings: plan.Warnings}
	switch plan.RawFormat { //nolint:exhaustive // text is the default
	case engine.PlanRawJSON:
		out.Format = "json"
	case engine.PlanRawXML:
		out.Format = "xml"
	}
	if len(out.Plan) > MaxReplyBytes/2 {
		out.Plan, out.Cut = truncateUTF8(out.Plan, MaxReplyBytes/2), true
	}
	return out
}
