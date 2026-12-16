package mcp

import (
	"bufio"
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"strconv"
	"time"

	"google.golang.org/protobuf/types/known/durationpb"
	"google.golang.org/protobuf/types/known/timestamppb"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Page sizes of ListAudit.
const (
	DefaultAuditLimit = 100
	MaxAuditLimit     = 1000
	// shortcut: reads only the newest 8 MiB of the log; upgrade when the log rotates.
	auditTailBytes = 8 << 20
)

// ReadAudit returns audit entries newest first. pageToken is the number of matching entries already returned.
func ReadAudit(path, connectionID string, limit uint32, pageToken string) (*queravuev1.ListAuditResponse, error) {
	offset := 0
	if pageToken != "" {
		n, err := strconv.Atoi(pageToken)
		if err != nil || n < 0 {
			return nil, errors.New("mcp: invalid audit page token")
		}
		offset = n
	}
	pageSize := int(limit)
	if pageSize <= 0 {
		pageSize = DefaultAuditLimit
	}
	pageSize = min(pageSize, MaxAuditLimit)
	lines, err := auditTail(path)
	if err != nil {
		return nil, err
	}
	resp := &queravuev1.ListAuditResponse{}
	seen := 0
	for i := len(lines) - 1; i >= 0; i-- {
		var l auditLine
		if json.Unmarshal(lines[i], &l) != nil || (connectionID != "" && l.ConnectionID != connectionID) {
			continue
		}
		seen++
		if seen <= offset {
			continue
		}
		if len(resp.Entries) == pageSize {
			resp.NextPageToken = strconv.Itoa(offset + pageSize)
			break
		}
		resp.Entries = append(resp.Entries, l.proto())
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

func auditTail(path string) ([][]byte, error) {
	f, err := os.Open(path) //nolint:gosec // path is the core-owned audit log
	if errors.Is(err, os.ErrNotExist) {
		return nil, nil
	}
	if err != nil {
		return nil, fmt.Errorf("mcp: open audit log: %w", err)
	}
	defer func() { _ = f.Close() }()
	info, err := f.Stat()
	if err != nil {
		return nil, fmt.Errorf("mcp: stat audit log: %w", err)
	}
	skipFirst := false
	if info.Size() > auditTailBytes {
		if _, err := f.Seek(-auditTailBytes, io.SeekEnd); err != nil {
			return nil, fmt.Errorf("mcp: seek audit log: %w", err)
		}
		skipFirst = true
	}
	r := bufio.NewReader(f)
	if skipFirst {
		_, _ = r.ReadBytes('\n')
	}
	data, err := io.ReadAll(r)
	if err != nil {
		return nil, fmt.Errorf("mcp: read audit log: %w", err)
	}
	return bytes.Split(bytes.TrimSpace(data), []byte("\n")), nil
}
