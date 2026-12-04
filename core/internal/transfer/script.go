package transfer

import (
	"bytes"
	"context"
	"errors"
	"io"
	"strconv"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	"github.com/doubledare704/queravue/core/internal/sqlsplit"
)

const scriptReadBytes = 256 << 10

const utf8BOM = "\xef\xbb\xbf"

var utf8BOMBytes = []byte(utf8BOM)

// ScriptResult is how a SQL script import ended.
type ScriptResult struct {
	Committed  uint64
	Statements uint64
	Line       uint64
	Err        *Error
}

// ScriptRunner executes a SQL script statement by statement as it arrives.
type ScriptRunner struct {
	Executor          engine.Executor
	Dialect           sqlsplit.Dialect
	MaxStatementBytes int
	BytesRead         func() uint64
	Progress          func(committed, bytesRead uint64) error
	AfterStatement    func(sql string)
}

type discardRows struct{}

func (discardRows) Columns([]engine.Column) error { return nil }
func (discardRows) Batch([][]engine.Value) error  { return nil }

// Run stops at the first failing statement and reports its line.
func (s *ScriptRunner) Run(ctx context.Context, src io.Reader) ScriptResult {
	limit := s.MaxStatementBytes
	if limit <= 0 {
		limit = 64 << 20
	}
	var res ScriptResult
	var pending []byte
	var delim string
	line := uint64(1)
	buf := make([]byte, scriptReadBytes)
	lastReport := time.Now()
	checkedBOM := false
	mysqlDelimPending := false
	for eof := false; !eof; {
		if err := ctx.Err(); err != nil {
			res.Err = Classify(err)
			return res
		}
		n, err := src.Read(buf)
		eof = errors.Is(err, io.EOF)
		if err != nil && !eof {
			res.Err = Classify(err)
			return res
		}
		if n == 0 && !eof {
			continue
		}
		prevLen := len(pending)
		pending = append(pending, buf[:n]...)
		if !checkedBOM && (len(pending) >= len(utf8BOMBytes) || eof) {
			checkedBOM = true
			if bytes.HasPrefix(pending, utf8BOMBytes) {
				rem := copy(pending, pending[len(utf8BOMBytes):])
				pending = pending[:rem]
				prevLen = max(0, prevLen-len(utf8BOMBytes))
			}
		}
		if s.Dialect == sqlsplit.MySQL && !mysqlDelimPending {
			overlap := max(0, prevLen-(len("delimiter")-1))
			if containsFoldASCII(pending[overlap:], "delimiter") {
				mysqlDelimPending = true
			}
		}
		if eof || prevLen == 0 || len(pending) <= scriptReadBytes || mayCompleteStatement(s.Dialect, pending, prevLen, delim, mysqlDelimPending) {
			text := string(pending)
			done, consumed, next := sqlsplit.SplitPrefix(s.Dialect, text, delim, eof)
			for _, r := range done {
				if err := ctx.Err(); err != nil {
					res.Err = Classify(err)
					return res
				}
				stmtLine := line + uint64(strings.Count(text[:r.Start], "\n")) //nolint:gosec // count is non-negative
				stmtSQL := r.Text(text)
				sum, execErr := s.Executor.Execute(ctx, engine.Statement{SQL: stmtSQL}, discardRows{})
				if execErr != nil {
					res.Line = stmtLine
					res.Err = Classify(execErr)
					res.Err.Message = "statement at line " + strconv.FormatUint(stmtLine, 10) + ": " + res.Err.Message
					return res
				}
				res.Statements++
				if s.AfterStatement != nil {
					s.AfterStatement(stmtSQL)
				}
				res.Committed += uint64(max(sum.RowsAffected, 0))
				if time.Since(lastReport) >= progressInterval {
					lastReport = time.Now()
					if err := s.Progress(res.Committed, s.BytesRead()); err != nil {
						res.Err = Classify(err)
						return res
					}
				}
			}
			if consumed > 0 {
				line += uint64(strings.Count(text[:consumed], "\n")) //nolint:gosec // count is non-negative
				rem := copy(pending, pending[consumed:])
				pending = pending[:rem]
				if s.Dialect == sqlsplit.MySQL {
					mysqlDelimPending = containsFoldASCII(pending, "delimiter")
				}
			}
			delim = next
		}
		if len(pending) > limit {
			trimmed := bytes.TrimLeft(pending, " \t\r\n")
			res.Line = line + uint64(bytes.Count(pending[:len(pending)-len(trimmed)], []byte{'\n'})) //nolint:gosec // count is non-negative
			res.Err = newError(KindParse, "statement at line %d is larger than %d bytes", res.Line, limit)
			return res
		}
	}
	return res
}

func mayCompleteStatement(d sqlsplit.Dialect, pending []byte, prevLen int, delim string, mysqlDelimPending bool) bool {
	if mysqlDelimPending {
		return true
	}
	if delim == "" {
		delim = ";"
	}
	overlap := max(0, prevLen-(len(delim)-1))
	if bytes.Contains(pending[overlap:], []byte(delim)) {
		return true
	}
	chunk := pending[prevLen:]
	switch d {
	case sqlsplit.MSSQL:
		return bytes.ContainsAny(chunk, "\n\r")
	case sqlsplit.Oracle:
		return bytes.IndexByte(chunk, '\n') >= 0
	default:
		return false
	}
}

func containsFoldASCII(haystack []byte, needle string) bool {
	n := len(needle)
	if n == 0 || len(haystack) < n {
		return false
	}
	for i := 0; i <= len(haystack)-n; i++ {
		match := true
		for j := range n {
			c := haystack[i+j]
			if c >= 'A' && c <= 'Z' {
				c += 'a' - 'A'
			}
			if c != needle[j] {
				match = false
				break
			}
		}
		if match {
			return true
		}
	}
	return false
}
