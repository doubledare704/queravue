package mcp

import (
	"context"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"strings"
	"time"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/history"
)

const historySource = "mcp"

type auditLine struct {
	Time           time.Time `json:"time"`
	Client         string    `json:"client"`
	Tool           string    `json:"tool"`
	ConnectionID   string    `json:"connection_id,omitempty"`
	Classification string    `json:"classification,omitempty"`
	ErrorKind      string    `json:"error_kind,omitempty"`
	Rows           uint64    `json:"rows"`
	DurationMS     int64     `json:"duration_ms"`
	Fingerprint    string    `json:"statement_fingerprint,omitempty"`
}

func fingerprint(statement string) string {
	if statement == "" {
		return ""
	}
	sum := sha256.Sum256([]byte(strings.ToLower(strings.Join(strings.Fields(statement), " "))))
	return hex.EncodeToString(sum[:8])
}

func (c *call) done(terr *toolError) {
	elapsed := c.s.now().Sub(c.started)
	line := auditLine{
		Time: c.s.now().UTC(), Client: c.client, Tool: c.tool, ConnectionID: c.connID, Classification: c.class,
		Rows: c.rows, DurationMS: elapsed.Milliseconds(), Fingerprint: fingerprint(c.statement),
	}
	if terr != nil {
		line.ErrorKind = strings.TrimPrefix(terr.Kind.String(), "MCP_ERROR_KIND_")
	}
	if c.s.audit != nil {
		b, _ := json.Marshal(line)
		if _, err := c.s.audit.Write(append(b, '\n')); err != nil {
			c.s.log.Error("mcp: write audit", "err", err)
		}
	}
	c.s.log.Info("mcp: call", "tool", c.tool, "client", c.client, "connection_id", c.connID, "rows", c.rows,
		"duration_ms", line.DurationMS, "error_kind", line.ErrorKind)
	if c.s.history == nil || c.statement == "" {
		return
	}
	e := history.Entry{ConnectionID: c.connID, QueryText: c.statement, StartedAt: c.started, Duration: elapsed,
		RowsAffected: c.rows, Source: historySource, ClientName: c.client}
	if terr != nil && terr.Kind != queravuev1.McpErrorKind_MCP_ERROR_KIND_UNSPECIFIED {
		e.Error = terr.Message
	}
	_, _ = c.s.history.Append(context.WithoutCancel(context.Background()), e)
}
