package tilerun

import (
	"context"
	"encoding/json"
	"fmt"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/mongosql"
	"github.com/doubledare704/queravue/core/internal/transfer"
)

// SQL Mode never emits these; refusing them guards against a translator bug
// turning a tile into a write or server-side code (ADR 0038 §3).
var forbiddenMongoOperators = map[string]bool{"$out": true, "$merge": true, "$function": true, "$accumulator": true, "$where": true}

const (
	// Canonical EJSON is larger than the reply it becomes, so documents are
	// read up to a multiple of the byte cap before the cap itself is applied.
	documentTextFactor = 4
	// Sparse documents widen every row, so the dense matrix is bounded too.
	maxTileColumns = 256
	maxTileCells   = 1 << 18
)

type docField struct {
	key string
	raw json.RawMessage
}

type tileDocument []docField

// RunMongoSQL runs SQL Mode text (ADR 0022) as a tile against database. The
// columns are the documents' top-level fields in first-seen order.
func RunMongoSQL(ctx context.Context, backend engine.ShellBackend, database, text string, b Bounds) (*queravuev1.ChartData, *queravuev1.DashboardError) {
	tr := mongosql.Translate(database, text)
	if tr.GetError() != nil {
		return nil, Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_QUERY_FAILED, tr.GetError().GetMessage(), "A Mongo tile runs one SQL Mode SELECT.")
	}
	for _, ejson := range []string{tr.GetFilterEjson(), tr.GetPipelineEjson()} {
		if op := forbiddenOperator(ejson); op != "" {
			return nil, Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_READ_ONLY, "the translated query uses "+op, "")
		}
	}
	runCtx, cancel := context.WithTimeout(ctx, b.Timeout)
	defer cancel()
	started := time.Now()
	docs, more, err := readDocuments(runCtx, backend, cursorSpec(tr, b), b)
	if err != nil {
		return nil, timeoutOr(runCtx, ctx, queryFailure(err))
	}
	sink, err := chartFromDocuments(runCtx, docs, b)
	if err != nil {
		return nil, timeoutOr(runCtx, ctx, queryFailure(err))
	}
	if more && !sink.data.Truncated {
		sink.data.Truncated = true
		sink.data.RowCountSeen++
	}
	return sink.finish(started), nil
}

func forbiddenOperator(ejson string) string {
	if ejson == "" {
		return ""
	}
	var v any
	if json.Unmarshal([]byte(ejson), &v) != nil {
		return "an unreadable filter or pipeline"
	}
	return forbiddenKey(v)
}

func forbiddenKey(v any) string {
	switch v := v.(type) {
	case map[string]any:
		for k, inner := range v {
			if forbiddenMongoOperators[k] {
				return k
			}
			if op := forbiddenKey(inner); op != "" {
				return op
			}
		}
	case []any:
		for _, inner := range v {
			if op := forbiddenKey(inner); op != "" {
				return op
			}
		}
	}
	return ""
}

func cursorSpec(tr *queravuev1.TranslateMongoSqlResponse, b Bounds) engine.CursorSpec {
	spec := engine.CursorSpec{
		Kind:       engine.CursorFind,
		Database:   tr.GetDatabase(),
		Collection: tr.GetCollection(),
		Filter:     tr.GetFilterEjson(),
		Projection: tr.GetProjectionEjson(),
		Sort:       tr.GetSortEjson(),
		Skip:       tr.GetSkip(),
		Limit:      uint64(b.Rows) + 1, //nolint:gosec // Rows is at most 5,000
		BatchSize:  b.Rows + 1,
		MaxTimeMS:  uint32(b.Timeout.Milliseconds()), //nolint:gosec // at most 30 s
	}
	if tr.Limit != nil {
		spec.Limit = min(spec.Limit, tr.GetLimit())
	}
	if tr.GetKind() == queravuev1.MongoSqlResultKind_MONGO_SQL_RESULT_KIND_AGGREGATE {
		spec = engine.CursorSpec{Kind: engine.CursorAggregate, Database: spec.Database, Collection: spec.Collection,
			Pipeline: tr.GetPipelineEjson(), Limit: uint64(b.Rows) + 1, BatchSize: spec.BatchSize, MaxTimeMS: spec.MaxTimeMS} //nolint:gosec // Rows is at most 5,000
	}
	return spec
}

// readDocuments keeps documents while they fit the row, text, column and cell
// budgets; more reports a document past them, which only marks truncation.
func readDocuments(ctx context.Context, backend engine.ShellBackend, spec engine.CursorSpec, b Bounds) (docs []tileDocument, more bool, err error) {
	cur, err := backend.OpenCursor(ctx, spec)
	if err != nil {
		return nil, false, err
	}
	defer func() { _ = cur.Close() }()
	textBytes := 0
	seen := map[string]bool{}
	for {
		raw, ok, err := cur.Next(ctx)
		if err != nil {
			return nil, false, err
		}
		if !ok {
			return docs, false, nil
		}
		if textBytes += len(raw); len(docs) == b.Rows || textBytes > documentTextFactor*b.Bytes {
			return docs, true, nil
		}
		doc := topLevelFields(raw)
		width := len(seen)
		for _, f := range doc {
			if !seen[f.key] {
				width++
			}
		}
		if width > maxTileColumns || (len(docs)+1)*width > maxTileCells {
			return docs, true, nil
		}
		for _, f := range doc {
			seen[f.key] = true
		}
		docs = append(docs, doc)
	}
}

// chartFromDocuments fills a sink; when the byte cap drops rows, the columns
// and kinds are inferred again from the rows it kept.
func chartFromDocuments(ctx context.Context, docs []tileDocument, b Bounds) (*cappedSink, error) {
	sink := newCappedSink(b)
	if err := fillSink(ctx, docs, sink); err != nil {
		return nil, err
	}
	kept := len(sink.data.Rows)
	if kept == len(docs) {
		return sink, nil
	}
	trimmed := newCappedSink(b)
	if err := fillSink(ctx, docs[:kept], trimmed); err != nil {
		return nil, err
	}
	trimmed.data.Truncated, trimmed.data.RowCountSeen = true, sink.data.RowCountSeen
	return trimmed, nil
}

func fillSink(ctx context.Context, docs []tileDocument, sink *cappedSink) error {
	keys, index := fieldOrder(docs)
	kinds := make([]engine.ValueKind, len(keys))
	row := make([]engine.Value, len(keys))
	for _, doc := range docs {
		if err := ctx.Err(); err != nil {
			return fmt.Errorf("mongo tile: %w", err)
		}
		clear(row)
		for _, f := range doc {
			row[index[f.key]] = transfer.EJSONScalar(f.raw)
		}
		if !sink.add([][]engine.Value{row}) {
			break
		}
		for i := range row {
			kinds[i] = mergeKind(kinds[i], row[i].Kind)
		}
	}
	cols := make([]engine.Column, len(keys))
	for i, k := range keys {
		if kinds[i] == engine.VNull {
			kinds[i] = engine.VText
		}
		cols[i] = engine.Column{Name: k, Kind: kinds[i]}
	}
	return sink.Columns(cols)
}

func fieldOrder(docs []tileDocument) ([]string, map[string]int) {
	var keys []string
	index := map[string]int{}
	for _, doc := range docs {
		for _, f := range doc {
			if _, ok := index[f.key]; !ok {
				index[f.key] = len(keys)
				keys = append(keys, f.key)
			}
		}
	}
	return keys, index
}

// topLevelFields reads keys literally: "a.b" is one field, not a path.
func topLevelFields(doc engine.Document) tileDocument {
	dec := json.NewDecoder(strings.NewReader(doc))
	if tok, err := dec.Token(); err != nil || tok != json.Delim('{') {
		return nil
	}
	var fields tileDocument
	for dec.More() {
		tok, err := dec.Token()
		if err != nil {
			return fields
		}
		var raw json.RawMessage
		if dec.Decode(&raw) != nil {
			return fields
		}
		if key, ok := tok.(string); ok {
			fields = append(fields, docField{key: key, raw: raw})
		}
	}
	return fields
}

// mergeKind is the kind two values of a column share: integers mixed with
// doubles are floats, other mixes are text.
func mergeKind(kind, k engine.ValueKind) engine.ValueKind {
	switch {
	case k == engine.VNull || k == kind:
		return kind
	case kind == engine.VNull:
		return k
	case numeric(kind) && numeric(k):
		return engine.VFloat
	}
	return engine.VText
}

func numeric(k engine.ValueKind) bool { return k == engine.VInt || k == engine.VFloat }
