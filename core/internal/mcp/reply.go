package mcp

import (
	"encoding/json"
	"math"
	"strconv"
	"time"
	"unicode/utf8"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// replyFromChart converts rows to JSON cells, cutting long text and keeping
// the reply within MaxReplyBytes.
func replyFromChart(data *queravuev1.ChartData) runQueryOut {
	out := runQueryOut{Columns: make([]columnOut, len(data.GetColumns())), Rows: [][]any{}, Truncated: data.GetTruncated(), ElapsedMS: data.GetElapsedMs()}
	for i, col := range data.GetColumns() {
		out.Columns[i] = columnOut{Name: col.GetName(), Type: col.GetTypeName()}
	}
	head, _ := json.Marshal(out.Columns)
	budget := MaxReplyBytes - len(head) - 512
	for _, row := range data.GetRows() {
		cells := make([]any, len(row.GetValues()))
		for i, v := range row.GetValues() {
			cells[i] = cell(v, &out.CellsCut)
		}
		size, _ := json.Marshal(cells)
		if budget -= len(size) + 1; budget < 0 {
			out.Truncated = true
			break
		}
		out.Rows = append(out.Rows, cells)
	}
	out.RowCount = len(out.Rows)
	return out
}

func cell(v *queravuev1.Value, cut *bool) any {
	switch k := v.GetKind().(type) {
	case *queravuev1.Value_BoolValue:
		return k.BoolValue
	case *queravuev1.Value_IntValue:
		return k.IntValue
	case *queravuev1.Value_DoubleValue:
		if math.IsNaN(k.DoubleValue) || math.IsInf(k.DoubleValue, 0) {
			return cutText(formatSpecial(k.DoubleValue), cut)
		}
		return k.DoubleValue
	case *queravuev1.Value_DecimalValue:
		return k.DecimalValue
	case *queravuev1.Value_TextValue:
		return cutText(k.TextValue, cut)
	case *queravuev1.Value_JsonValue:
		return cutText(k.JsonValue, cut)
	case *queravuev1.Value_UuidValue:
		return k.UuidValue
	case *queravuev1.Value_BytesValue:
		return "<" + itoa(len(k.BytesValue)) + " bytes of binary data>"
	case *queravuev1.Value_TimestampValue:
		return k.TimestampValue.AsTime().Format(time.RFC3339Nano)
	case *queravuev1.Value_ArrayValue:
		items := make([]any, len(k.ArrayValue.GetValues()))
		for i, item := range k.ArrayValue.GetValues() {
			items[i] = cell(item, cut)
		}
		return items
	}
	return nil
}

func formatSpecial(f float64) string {
	switch {
	case math.IsNaN(f):
		return "NaN"
	case f > 0:
		return "Infinity"
	}
	return "-Infinity"
}

func cutText(s string, cut *bool) string {
	if len(s) <= MaxCellBytes {
		return s
	}
	*cut = true
	return truncateUTF8(s, MaxCellBytes) + "…"
}

func truncateUTF8(s string, n int) string {
	for n > 0 && !utf8.RuneStart(s[n]) {
		n--
	}
	return s[:n]
}

func itoa(n int) string { return strconv.Itoa(n) }
