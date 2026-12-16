package mcp

import (
	"bytes"
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"strconv"
	"strings"
	"time"

	"google.golang.org/protobuf/types/known/durationpb"
	"google.golang.org/protobuf/types/known/timestamppb"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Page sizes of ListAudit and the retention of the audit log (ADR 0041 §4).
const (
	DefaultAuditLimit = 100
	MaxAuditLimit     = 1000
	AuditFileBytes    = 4 << 20
	AuditFiles        = 3
)

// Audit page token errors.
var (
	ErrInvalidAuditToken = errors.New("mcp: invalid audit page token")
	ErrStaleAuditToken   = errors.New("mcp: the audit log rotated since this page token was issued; start again")
)

// ReadAudit returns audit entries newest first. The page token holds the number of matching
// entries older than the page, counted from the oldest retained one, so appends do not move it;
// it also holds a fingerprint of the oldest retained line, so a rotation invalidates it.
func ReadAudit(path, connectionID string, limit uint32, pageToken string) (*queravuev1.ListAuditResponse, error) {
	pageSize := int(limit)
	if pageSize <= 0 {
		pageSize = DefaultAuditLimit
	}
	pageSize = min(pageSize, MaxAuditLimit)
	lines, err := auditLines(path)
	if err != nil {
		return nil, err
	}
	generation := ""
	if len(lines) > 0 {
		sum := sha256.Sum256(lines[0])
		generation = hex.EncodeToString(sum[:6])
	}
	var matches []auditLine
	for _, raw := range lines {
		var l auditLine
		if json.Unmarshal(raw, &l) == nil && (connectionID == "" || l.ConnectionID == connectionID) {
			matches = append(matches, l)
		}
	}
	end := len(matches)
	if pageToken != "" {
		count, gen, ok := strings.Cut(pageToken, ":")
		n, err := strconv.Atoi(count)
		if !ok || err != nil || n < 0 {
			return nil, ErrInvalidAuditToken
		}
		if gen != generation {
			return nil, ErrStaleAuditToken
		}
		end = min(n, end)
	}
	start := max(end-pageSize, 0)
	resp := &queravuev1.ListAuditResponse{}
	for i := end - 1; i >= start; i-- {
		resp.Entries = append(resp.Entries, matches[i].proto())
	}
	if start > 0 {
		resp.NextPageToken = strconv.Itoa(start) + ":" + generation
	}
	return resp, nil
}

func (l auditLine) proto() *queravuev1.McpAuditEntry {
	kind := queravuev1.McpErrorKind_MCP_ERROR_KIND_UNSPECIFIED
	if v, ok := queravuev1.McpErrorKind_value["MCP_ERROR_KIND_"+l.ErrorKind]; ok && l.ErrorKind != "" {
		kind = queravuev1.McpErrorKind(v)
	}
	return &queravuev1.McpAuditEntry{
		Time: timestamppb.New(l.Time), ClientName: l.Client, Tool: l.Tool, ConnectionId: l.ConnectionID,
		Classification: l.Classification, ErrorKind: kind, Rows: l.Rows,
		Duration: durationpb.New(time.Duration(l.DurationMS) * time.Millisecond), StatementFingerprint: l.Fingerprint,
	}
}

// auditLines returns the retained lines of the rotating log, oldest first.
func auditLines(path string) ([][]byte, error) {
	var out [][]byte
	for i := AuditFiles - 1; i >= 0; i-- {
		name := path
		if i > 0 {
			name = path + "." + strconv.Itoa(i)
		}
		data, err := os.ReadFile(name) //nolint:gosec // path is the core-owned audit log
		if errors.Is(err, os.ErrNotExist) {
			continue
		}
		if err != nil {
			return nil, fmt.Errorf("mcp: read audit log: %w", err)
		}
		for _, line := range bytes.Split(data, []byte("\n")) {
			if len(bytes.TrimSpace(line)) > 0 {
				out = append(out, line)
			}
		}
	}
	return out, nil
}
