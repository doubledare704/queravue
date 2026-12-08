// Package datacompare reads both sides of a table pair in matching key ranges and joins them in a datadiff.Store.
package datacompare

import (
	"context"
	"errors"
	"fmt"
	"strings"

	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

// Row is one full row as column names and values.
type Row struct {
	Names  []string
	Values []engine.Value
}

// Coverage describes what a pair compares.
type Coverage struct {
	ColumnsCompared, ColumnsTotal uint32
	Warnings                      []string
	Tolerant                      bool
}

// Pair reads and compares one table pair. Keys travel as canonical key text.
type Pair interface {
	// Open starts the read-only transactions the sides need; the result ends them.
	Open(ctx context.Context) (func(), error)
	// Scan streams rows with after < key <= upTo in key order; nil bounds are open, limit 0 means no limit.
	Scan(ctx context.Context, side datadiff.Side, after, upTo []string, limit uint64, emit func([]datadiff.Entry) error) error
	// Rows fetches full rows by key, indexed by KeyID.
	Rows(ctx context.Context, side datadiff.Side, keys [][]string) (map[string]Row, error)
	// Differing names the columns whose values differ, as the source and the target call them.
	Differing(source, target Row) (sourceNames, targetNames []string)
	// EncodeKey builds the stored key bytes from key text.
	EncodeKey(texts []string) ([]byte, error)
	Coverage() Coverage
}

// Endpoint is one side of a pair: a live connection and how to run statements on it.
type Endpoint struct {
	EngineID   string
	Conn       engine.Conn
	Dialect    sqldialect.Dialect
	Table      *pb.TableRef
	Production bool
	Throttle   *Throttle
	// Begin takes the session's statement slot.
	Begin func(context.Context) (context.Context, func(), error)
}

// KeyID is the map index of a key in Rows.
func KeyID(parts []string) string { return strings.Join(parts, "\x00") }

// NewPair resolves the pair against both catalogs before any row is read.
func NewPair(ctx context.Context, spec *pb.TablePair, source, target Endpoint) (Pair, error) {
	switch {
	case source.Dialect == nil && target.Dialect == nil:
		return newMongoPair(spec, source, target)
	case source.Dialect == nil || target.Dialect == nil:
		return nil, fmt.Errorf("%w: a document store cannot be compared with a SQL engine", errUnsupported)
	}
	return newSQLPair(ctx, spec, source, target)
}

var errUnsupported = errors.New("UNSUPPORTED")

// IsUnsupported reports an engine pair or object the diff does not handle.
func IsUnsupported(err error) bool { return errors.Is(err, errUnsupported) }

func cloneValue(v engine.Value) engine.Value {
	v.Bytes = append([]byte(nil), v.Bytes...)
	if v.Array != nil {
		array := make([]engine.Value, len(v.Array))
		for i, item := range v.Array {
			array[i] = cloneValue(item)
		}
		v.Array = array
	}
	return v
}
