package tilerun

import (
	"context"
	"encoding/json"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/mongosql"
	"github.com/doubledare704/queravue/core/internal/transfer"
)

// SQL Mode never emits these; refusing them guards against a translator bug
// turning a tile into a write or server-side code (ADR 0038 §3).
var forbiddenMongoOperators = []string{`"$out"`, `"$merge"`, `"$function"`, `"$accumulator"`, `"$where"`}

// Canonical EJSON is larger than the reply it becomes, so documents are read
// up to a multiple of the byte cap before the cap itself is applied.
const documentTextFactor = 4

// RunMongoSQL runs SQL Mode text (ADR 0022) as a tile against database. The
// columns are the documents' top-level fields in first-seen order.
func RunMongoSQL(ctx context.Context, backend engine.ShellBackend, database, text string, b Bounds) (*queravuev1.ChartData, *queravuev1.DashboardError) {
	tr := mongosql.Translate(database, text)
	if tr.GetError() != nil {
		return nil, Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_QUERY_FAILED, tr.GetError().GetMessage(), "A Mongo tile runs one SQL Mode SELECT.")
	}
	for _, op := range forbiddenMongoOperators {
		if strings.Contains(tr.GetFilterEjson(), op) || strings.Contains(tr.GetPipelineEjson(), op) {
			return nil, Failure(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_NOT_READ_ONLY, "the translated query uses "+strings.Trim(op, `"`), "")
		}
	}
	runCtx, cancel := context.WithTimeout(ctx, b.Timeout)
	defer cancel()
	started := time.Now()
	docs, textCapped, err := readDocuments(runCtx, backend, cursorSpec(tr, b), b)
	if err != nil {
		return nil, timeoutOr(runCtx, ctx, queryFailure(err))
	}
	sink := newCappedSink(b)
	documentsToRows(docs, sink)
	if textCapped {
		sink.data.Truncated = true
	}
	return sink.finish(started), nil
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
			Pipeline: tr.GetPipelineEjson(), BatchSize: spec.BatchSize, MaxTimeMS: spec.MaxTimeMS}
	}
	return spec
}

func readDocuments(ctx context.Context, backend engine.ShellBackend, spec engine.CursorSpec, b Bounds) (docs []engine.Document, textCapped bool, err error) {
	cur, err := backend.OpenCursor(ctx, spec)
	if err != nil {
		return nil, false, err
	}
	defer func() { _ = cur.Close() }()
	textBytes := 0
	for len(docs) <= b.Rows {
		doc, ok, err := cur.Next(ctx)
		if err != nil {
			return nil, false, err
		}
		if !ok {
			return docs, false, nil
		}
		if textBytes += len(doc); textBytes > documentTextFactor*b.Bytes {
			return docs, true, nil
		}
		docs = append(docs, doc)
	}
	return docs, false, nil
}

func documentsToRows(docs []engine.Document, sink *cappedSink) {
	keys := fieldOrder(docs)
	extract := transfer.NewPathExtractor(keys, true)
	rows := make([][]engine.Value, 0, len(docs))
	for _, doc := range docs {
		row, err := extract.Row(doc)
		if err != nil {
			row = make([]engine.Value, len(keys))
		}
		rows = append(rows, row)
	}
	cols := extract.Columns(keys)
	for i := range cols {
		cols[i].Kind = commonKind(rows, i)
	}
	_ = sink.Columns(cols)
	_ = sink.Batch(rows)
}

func fieldOrder(docs []engine.Document) []string {
	var keys []string
	seen := map[string]bool{}
	for _, doc := range docs {
		for _, k := range topLevelKeys(doc) {
			if !seen[k] {
				seen[k] = true
				keys = append(keys, k)
			}
		}
	}
	return keys
}

func topLevelKeys(doc engine.Document) []string {
	dec := json.NewDecoder(strings.NewReader(doc))
	if tok, err := dec.Token(); err != nil || tok != json.Delim('{') {
		return nil
	}
	var keys []string
	for dec.More() {
		tok, err := dec.Token()
		if err != nil {
			return keys
		}
		var skip json.RawMessage
		if dec.Decode(&skip) != nil {
			return keys
		}
		if key, ok := tok.(string); ok {
			keys = append(keys, key)
		}
	}
	return keys
}

// commonKind is the kind every non-null value of column i shares (integers
// mixed with doubles are floats), else text.
func commonKind(rows [][]engine.Value, i int) engine.ValueKind {
	kind := engine.VNull
	for _, row := range rows {
		switch k := row[i].Kind; {
		case k == engine.VNull || k == kind:
		case kind == engine.VNull:
			kind = k
		case numeric(kind) && numeric(k):
			kind = engine.VFloat
		default:
			return engine.VText
		}
	}
	if kind == engine.VNull {
		return engine.VText
	}
	return kind
}

func numeric(k engine.ValueKind) bool { return k == engine.VInt || k == engine.VFloat }
