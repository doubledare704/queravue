package datacompare

import (
	"context"
	"fmt"
	"slices"
	"strings"

	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const idSort = `{"_id":1}`

type mongoSide struct {
	Endpoint
	docs    engine.DocumentStore
	ignored []string
}

type mongoPair struct{ sides [2]mongoSide }

func newMongoPair(spec *pb.TablePair, source, target Endpoint) (Pair, error) {
	if len(spec.GetColumnMap()) > 0 || len(spec.GetTolerances()) > 0 ||
		(len(spec.GetKeyColumns()) > 0 && !slices.Equal(spec.GetKeyColumns(), []string{"_id"})) {
		return nil, fmt.Errorf("%w: collections compare by _id with matching field names and no tolerance", datadiff.ErrInvalid)
	}
	pair := &mongoPair{}
	for i, endpoint := range []Endpoint{source, target} {
		docs, ok := engine.As[engine.DocumentStore](endpoint.Conn)
		if !ok {
			return nil, fmt.Errorf("%w: engine has no documents to compare", errUnsupported)
		}
		pair.sides[i] = mongoSide{Endpoint: endpoint, docs: docs}
	}
	pair.sides[datadiff.Source].ignored = spec.GetIgnoredColumns()
	pair.sides[datadiff.Target].ignored = spec.GetIgnoredTargetColumns()
	return pair, nil
}

func (*mongoPair) Open(context.Context) (func(), error) { return func() {}, nil }

func (*mongoPair) EncodeKey(texts []string) ([]byte, error) {
	if len(texts) != 1 {
		return nil, datadiff.ErrKeyMissing
	}
	return datadiff.EncodeDocumentID(texts[0])
}

func (*mongoPair) Coverage() Coverage { return Coverage{} }

func (s *mongoSide) find(ctx context.Context, filter string, limit uint64, handle func([]engine.Document) error) error {
	ctx, finish, err := s.Begin(ctx)
	if err != nil {
		return err
	}
	defer finish()
	return s.docs.Find(ctx, engine.FindOptions{
		Database: s.Table.GetDatabase(), Collection: s.Table.GetTable(), Filter: filter, Sort: idSort, Limit: limit,
	}, docSink(handle))
}

type docSink func([]engine.Document) error

func (f docSink) Batch(docs []engine.Document) error { return f(docs) }

func idRange(after, upTo []string) string {
	var bounds []string
	if after != nil {
		bounds = append(bounds, `"$gt":`+after[0])
	}
	if upTo != nil {
		bounds = append(bounds, `"$lte":`+upTo[0])
	}
	if len(bounds) == 0 {
		return ""
	}
	return `{"_id":{` + strings.Join(bounds, ",") + `}}`
}

func (p *mongoPair) Scan(ctx context.Context, side datadiff.Side, after, upTo []string, limit uint64, emit func([]datadiff.Entry) error) error {
	s := &p.sides[side]
	return s.find(ctx, idRange(after, upTo), limit, func(docs []engine.Document) error {
		entries := make([]datadiff.Entry, len(docs))
		for i, doc := range docs {
			hashed, err := datadiff.HashDocument(doc, s.ignored)
			if err != nil {
				return err
			}
			entries[i] = datadiff.Entry{Key: hashed.Key, Hash: hashed.Hash}
		}
		if err := emit(entries); err != nil {
			return err
		}
		return s.Throttle.Wait(ctx, len(docs))
	})
}

func (p *mongoPair) Rows(ctx context.Context, side datadiff.Side, keys [][]string) (map[string]Row, error) {
	s := &p.sides[side]
	result := make(map[string]Row, len(keys))
	for batch := range slices.Chunk(keys, keysPerLookup) {
		ids := make([]string, len(batch))
		requested := make(map[string]string, len(batch))
		for i, key := range batch {
			if len(key) != 1 {
				return nil, datadiff.ErrKeyMissing
			}
			canonical, err := datadiff.CanonicalDocumentID(key[0])
			if err != nil {
				return nil, fmt.Errorf("%w: _id text", datadiff.ErrInvalid)
			}
			ids[i] = canonical
			requested[canonical] = KeyID(key)
		}
		filter := `{"_id":{"$in":[` + strings.Join(ids, ",") + `]}}`
		err := s.find(ctx, filter, 0, func(docs []engine.Document) error {
			for _, doc := range docs {
				hashed, err := datadiff.HashDocument(doc, s.ignored)
				if err != nil {
					return err
				}
				fields, err := datadiff.FieldTexts(doc)
				if err != nil {
					return err
				}
				result[requested[hashed.ID]] = documentRow(fields, s.ignored)
			}
			return nil
		})
		if err != nil {
			return nil, err
		}
	}
	return result, nil
}

func documentRow(fields map[string]string, ignored []string) Row {
	var row Row
	for name := range fields {
		if !slices.Contains(ignored, name) {
			row.Names = append(row.Names, name)
		}
	}
	slices.Sort(row.Names)
	for _, name := range row.Names {
		row.Values = append(row.Values, engine.Text(fields[name]))
	}
	return row
}

func (*mongoPair) Differing(source, target Row) (sourceNames, targetNames []string) {
	var names []string
	for i, name := range source.Names {
		j := slices.Index(target.Names, name)
		if j < 0 || target.Values[j].Str != source.Values[i].Str {
			names = append(names, name)
		}
	}
	for _, name := range target.Names {
		if !slices.Contains(source.Names, name) {
			names = append(names, name)
		}
	}
	return names, names
}
