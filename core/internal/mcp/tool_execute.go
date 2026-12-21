package mcp

import (
	"context"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/explain"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/readonly"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

type executeIn struct {
	Connection string `json:"connection" jsonschema:"connection id or name from list_connections with access read_write"`
	SQL        string `json:"sql" jsonschema:"one statement that changes data or schema; a person approves it first"`
}

type executeOut struct {
	RowsAffected int64    `json:"rows_affected"`
	ElapsedMS    uint32   `json:"elapsed_ms"`
	Notices      []string `json:"notices,omitempty"`
}

func (s *server) execute(ctx context.Context, req *mcpsdk.CallToolRequest, in executeIn) (*mcpsdk.CallToolResult, executeOut, error) {
	c := s.begin("execute", req)
	out, terr := s.runApproved(ctx, c, in)
	return reply(c, out, terr)
}

func (s *server) runApproved(ctx context.Context, c *call, in executeIn) (executeOut, *toolError) {
	if in.SQL == "" {
		return executeOut{}, invalid("give the statement in sql")
	}
	rec, terr := s.resolve(ctx, in.Connection)
	c.connID = rec.ID
	if terr != nil {
		return executeOut{}, terr
	}
	if rec.McpAccess != connections.McpAccessReadWrite {
		return executeOut{}, refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_ACCESS_DENIED,
			"this connection is read-only for MCP", "Use run_query, or ask the user to allow writes in Queravue's settings.")
	}
	if !s.approvals.hasApprover() {
		return executeOut{}, noApprover()
	}
	statement, class, terr := s.classifyForApproval(ctx, rec.ID, in.SQL)
	c.statement, c.class = statement, class
	if terr != nil {
		return executeOut{}, terr
	}
	id, p, ok := s.approvals.enqueue(queued{client: c.client, connectionID: rec.ID, connectionName: rec.Name, statement: statement, class: class})
	if !ok {
		if !s.approvals.hasApprover() {
			return executeOut{}, noApprover()
		}
		return executeOut{}, refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_QUERY_FAILED, "too many writes are waiting for approval", "Wait for the person to decide on the pending ones.")
	}
	if terr := s.awaitDecision(ctx, id, p, rec.ID); terr != nil {
		return executeOut{}, terr
	}
	return s.runWrite(ctx, c, rec.ID, statement)
}

func noApprover() *toolError {
	return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_NO_APPROVER, "no Queravue window is open to approve writes",
		"Ask the user to open Queravue, then try again.")
}

// classifyForApproval needs the connection's dialect, so it connects and lets go before the wait.
func (s *server) classifyForApproval(ctx context.Context, id, text string) (statement, class string, terr *toolError) {
	t, terr := s.open(ctx, &call{}, id, false)
	if terr != nil {
		return text, "", terr
	}
	defer t.close()
	if t.dialect == nil {
		return text, "", invalid("this connection cannot run SQL")
	}
	stmt, err := explain.SingleStatement(t.dialect.Lexer(), text)
	if err != nil {
		return text, "", invalid("execute takes exactly one statement")
	}
	if t.dialect.Lexer() == sqlsplit.MSSQL && readonly.HasSecondTSQLStatement(stmt) {
		return text, "", invalid("execute takes exactly one statement")
	}
	if refusal := rbacSQLRefusal(t.dialect.Lexer(), text); refusal != "" {
		// Return empty statement so a password in CREATE USER / SET PASSWORD never reaches history.
		return "", "rbac", refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_ACCESS_DENIED, refusal, "Manage users, roles and grants in Queravue's Users & Roles panel.")
	}
	return stmt, classify(t.dialect.Lexer(), stmt), nil
}

// awaitDecision blocks until the queued write ends; only an approval returns nil.
func (s *server) awaitDecision(ctx context.Context, id string, p *pendingWrite, connID string) *toolError {
	expiry := s.approvals.clock.NewTimer(ApprovalTimeout)
	defer expiry.Stop()
	poll := s.approvals.clock.NewTimer(revokeCheckPeriod)
	defer func() { poll.Stop() }()
	for {
		select {
		case outcome := <-p.outcome:
			return outcomeError(outcome)
		case <-ctx.Done():
			s.approvals.resolve(id, queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_CANCELLED)
			return outcomeError(queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_CANCELLED)
		case <-expiry.C():
			s.approvals.resolve(id, queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_TIMED_OUT)
			return outcomeError(<-p.outcome)
		case <-poll.C():
			if s.stillWritable(ctx, connID) == nil {
				poll = s.approvals.clock.NewTimer(revokeCheckPeriod)
				continue
			}
			if ctx.Err() != nil {
				s.approvals.resolve(id, queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_CANCELLED)
				return outcomeError(queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_CANCELLED)
			}
			s.approvals.resolve(id, queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_REVOKED)
			return outcomeError(<-p.outcome)
		}
	}
}

func (s *server) stillWritable(ctx context.Context, connID string) *toolError {
	rec, terr := s.resolve(ctx, connID)
	if terr != nil {
		return terr
	}
	if rec.McpAccess != connections.McpAccessReadWrite {
		return revoked()
	}
	return nil
}

func revoked() *toolError {
	return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_REVOKED, "write access to this connection was withdrawn while the write waited", "")
}

func outcomeError(o queravuev1.ApprovalOutcome) *toolError {
	switch o { //nolint:exhaustive // unspecified is never resolved
	case queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_APPROVED:
		return nil
	case queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_DENIED:
		return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_DENIED, "the user denied this statement", "Do not retry it unchanged.")
	case queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_TIMED_OUT:
		return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_TIMEOUT, "nobody approved the statement within 120 seconds, so it was refused", "")
	case queravuev1.ApprovalOutcome_APPROVAL_OUTCOME_REVOKED:
		return revoked()
	}
	return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_UNSPECIFIED, "the call was cancelled", "")
}

// runWrite re-checks the live policy, so an approval never outlives a revoke.
func (s *server) runWrite(ctx context.Context, c *call, id, statement string) (executeOut, *toolError) {
	if terr := s.stillWritable(ctx, id); terr != nil {
		return executeOut{}, terr
	}
	t, terr := s.open(ctx, c, id, true)
	if terr != nil {
		return executeOut{}, terr
	}
	defer t.close()
	if !t.writes {
		return executeOut{}, revoked()
	}
	// decision.Execute may be the read-only executor; an approved write needs the plain one.
	ex, ok := engine.As[engine.Executor](t.conn)
	if !ok {
		return executeOut{}, invalid("this connection cannot run SQL")
	}
	runCtx, cancel := context.WithTimeout(ctx, MaxTimeout)
	defer cancel()
	sink := &countingSink{}
	sum, err := ex.Execute(runCtx, engine.Statement{SQL: statement}, sink)
	if err != nil {
		return executeOut{}, s.failure(runCtx, "execute", err)
	}
	c.rows = uint64(max(sum.RowsAffected, 0))
	return executeOut{RowsAffected: sum.RowsAffected, ElapsedMS: uint32(sum.Duration.Milliseconds()), Notices: sum.Notices}, nil //nolint:gosec // bounded by MaxTimeout
}

type countingSink struct{}

func (*countingSink) Columns([]engine.Column) error { return nil }
func (*countingSink) Batch([][]engine.Value) error  { return nil }
