package mcp

import (
	"encoding/json"
	"errors"
	"strings"

	mcpsdk "github.com/modelcontextprotocol/go-sdk/mcp"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/readonly"
)

type toolError struct {
	Kind    queravuev1.McpErrorKind
	Message string
	Hint    string
}

func refuse(kind queravuev1.McpErrorKind, message, hint string) *toolError {
	return &toolError{Kind: kind, Message: message, Hint: hint}
}

func invalid(message string) *toolError {
	return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_INVALID_ARGUMENTS, message, "")
}

func (e *toolError) result() *mcpsdk.CallToolResult {
	body, _ := json.Marshal(map[string]any{"error": map[string]string{
		"kind":    strings.TrimPrefix(e.Kind.String(), "MCP_ERROR_KIND_"),
		"message": e.Message,
		"hint":    e.Hint,
	}})
	return &mcpsdk.CallToolResult{IsError: true, Content: []mcpsdk.Content{&mcpsdk.TextContent{Text: string(body)}}}
}

func accessError(err error) *toolError {
	switch {
	case err == nil:
		return nil
	case errors.Is(err, readonly.ErrProductionRefused):
		return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_PRODUCTION_REFUSED,
			"production connections are never served over MCP", "Use a non-production connection.")
	case errors.Is(err, readonly.ErrMcpOff):
		return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_ACCESS_DENIED,
			"MCP access is off for this connection", "Turn on MCP access for the connection in Queravue's settings.")
	case errors.Is(err, readonly.ErrUnavailable):
		return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_READ_ONLY_UNAVAILABLE,
			"this engine cannot enforce a read-only context and the connection's account is not verified read-only",
			"Connect with an account that can only read (SELECT and VIEW permissions).")
	case errors.Is(err, readonly.ErrNoSQL):
		return invalid("this connection cannot run SQL")
	}
	return refuse(queravuev1.McpErrorKind_MCP_ERROR_KIND_UNSPECIFIED, "the call failed", "")
}

func queryError(f *queravuev1.DashboardError) *toolError {
	kinds := map[queravuev1.DashboardErrorKind]queravuev1.McpErrorKind{
		queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_READ_ONLY:         queravuev1.McpErrorKind_MCP_ERROR_KIND_NOT_READ_ONLY,
		queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_READ_ONLY_UNAVAILABLE: queravuev1.McpErrorKind_MCP_ERROR_KIND_READ_ONLY_UNAVAILABLE,
		queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_TIMEOUT:               queravuev1.McpErrorKind_MCP_ERROR_KIND_TIMEOUT,
		queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_QUERY_FAILED:          queravuev1.McpErrorKind_MCP_ERROR_KIND_QUERY_FAILED,
		queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE:    queravuev1.McpErrorKind_MCP_ERROR_KIND_INVALID_ARGUMENTS,
		queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID:               queravuev1.McpErrorKind_MCP_ERROR_KIND_INVALID_ARGUMENTS,
	}
	e := &toolError{Kind: kinds[f.GetKind()], Message: f.GetMessage()}
	switch e.Kind { //nolint:exhaustive // other kinds carry the message unchanged
	case queravuev1.McpErrorKind_MCP_ERROR_KIND_NOT_READ_ONLY:
		e.Hint = "run_query runs one read statement; it never changes data."
	case queravuev1.McpErrorKind_MCP_ERROR_KIND_TIMEOUT:
		e.Message, e.Hint = "the query ran past its timeout and was cancelled", "Filter or aggregate in SQL, or ask for less."
	case queravuev1.McpErrorKind_MCP_ERROR_KIND_READ_ONLY_UNAVAILABLE:
		e.Hint = "Connect with an account that can only read (SELECT and VIEW permissions)."
	}
	return e
}

func errorsAsEngine(err error) (*engine.Error, bool) { return errors.AsType[*engine.Error](err) }
