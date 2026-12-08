package datacompare

import (
	"context"
	"fmt"
	"slices"
	"strings"

	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
)

// SQLSyncAccess exposes resolved column metadata and row hashing for data sync.
type SQLSyncAccess interface {
	Pair
	SideEndpoint(side datadiff.Side) Endpoint
	Resolved() datadiff.Pair
	HashRow(side datadiff.Side, row Row) (datadiff.RowHash, error)
	KeyValues(side datadiff.Side, texts []string) ([]engine.Value, error)
	ReadRowsInTx(ctx context.Context, ex engine.Executor, side datadiff.Side, keys [][]string) (map[string]Row, error)
}

// MongoSyncAccess exposes raw EJSON document access and hashing for data sync.
type MongoSyncAccess interface {
	Pair
	SideEndpoint(side datadiff.Side) Endpoint
	Ignored(side datadiff.Side) []string
	Documents(ctx context.Context, side datadiff.Side, keys [][]string) (map[string]engine.Document, error)
	HashDoc(side datadiff.Side, doc engine.Document) (datadiff.Document, error)
}

var (
	_ SQLSyncAccess   = (*sqlPair)(nil)
	_ MongoSyncAccess = (*mongoPair)(nil)
)

func (p *sqlPair) SideEndpoint(side datadiff.Side) Endpoint { return p.sides[side].Endpoint }
func (p *sqlPair) Resolved() datadiff.Pair                  { return p.resolved }

func (p *sqlPair) HashRow(side datadiff.Side, row Row) (datadiff.RowHash, error) {
	return datadiff.HashRow(row.Values, p.sides[side].encoders)
}

func (p *sqlPair) KeyValues(side datadiff.Side, texts []string) ([]engine.Value, error) {
	return p.sides[side].keyValues(texts)
}

// ReadRowsInTx reads full rows by key inside an already-open transaction, using row locks where supported.
func (p *sqlPair) ReadRowsInTx(ctx context.Context, ex engine.Executor, side datadiff.Side, keys [][]string) (map[string]Row, error) {
	s := &p.sides[side]
	result := make(map[string]Row, len(keys))
	for batch := range slices.Chunk(keys, keysPerLookup) {
		values := make([][]engine.Value, 0, len(batch))
		for _, key := range batch {
			parsed, err := s.keyValues(key)
			if err != nil {
				return nil, err
			}
			values = append(values, parsed)
		}
		sql, params := s.selectKeysLocked(values)
		sink := &rowSink{side: s, ctx: ctx, rows: result}
		if _, err := ex.Execute(ctx, engine.Statement{SQL: sql, Params: params}, sink); err != nil {
			return nil, err
		}
		if sink.err != nil {
			return nil, sink.err
		}
	}
	return result, nil
}

func (p *mongoPair) SideEndpoint(side datadiff.Side) Endpoint { return p.sides[side].Endpoint }
func (p *mongoPair) Ignored(side datadiff.Side) []string      { return p.sides[side].ignored }

func (p *mongoPair) HashDoc(side datadiff.Side, doc engine.Document) (datadiff.Document, error) {
	return datadiff.HashDocument(doc, p.sides[side].ignored)
}

func (p *mongoPair) Documents(ctx context.Context, side datadiff.Side, keys [][]string) (map[string]engine.Document, error) {
	s := &p.sides[side]
	result := make(map[string]engine.Document, len(keys))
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
				if keyID, ok := requested[hashed.ID]; ok {
					result[keyID] = doc
				}
			}
			return nil
		})
		if err != nil {
			return nil, err
		}
	}
	return result, nil
}
