package mockdata

import (
	"bytes"
	"crypto/sha256"
	"encoding/binary"
	"fmt"
	"math"
	"strconv"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const (
	maxUniqueRetries = 64
	maxUniqueTracked = 1_000_000
)

type uniqueGenerator struct {
	target TargetRef
	col    string
	inner  colGenerator
	limit  int
	// Store 128-bit digests instead of raw strings so 1M unique rows stay within the RSS budget.
	seen map[[2]uint64]struct{}
	ints map[int64]struct{}
}

func newUniqueGenerator(target TargetRef, col string, inner colGenerator) *uniqueGenerator {
	return &uniqueGenerator{target: target, col: col, inner: inner, limit: maxUniqueTracked}
}

func (g *uniqueGenerator) maxTracked() int {
	if g.limit > 0 {
		return g.limit
	}
	return maxUniqueTracked
}

func (g *uniqueGenerator) next(ctxGen *genContext) (generatedValue, error) {
	maxTracked := g.maxTracked()
	for range maxUniqueRetries {
		v, err := g.inner.next(ctxGen)
		if err != nil {
			return generatedValue{}, err
		}
		if v.val.Kind == engine.VNull {
			return v, nil
		}
		if len(g.ints)+len(g.seen) >= maxTracked {
			return generatedValue{}, &Error{
				Kind:    ErrUniqueExhausted,
				Message: fmt.Sprintf("exceeded maximum tracked unique values (%d); use sequence for larger unique columns", maxTracked),
				Target:  &g.target,
				Column:  g.col,
			}
		}
		if v.val.Kind == engine.VInt && len(v.fields) == 0 && len(v.elements) == 0 {
			if g.ints == nil {
				g.ints = map[int64]struct{}{}
			}
			if _, dup := g.ints[v.val.Int]; dup {
				continue
			}
			g.ints[v.val.Int] = struct{}{}
			return v, nil
		}
		key := uniqueValueHash(v)
		if g.seen == nil {
			g.seen = map[[2]uint64]struct{}{}
		}
		if _, dup := g.seen[key]; dup {
			continue
		}
		g.seen[key] = struct{}{}
		return v, nil
	}
	return generatedValue{}, &Error{
		Kind:    ErrUniqueExhausted,
		Message: fmt.Sprintf("exhausted unique values after %d attempts", maxUniqueRetries),
		Target:  &g.target,
		Column:  g.col,
	}
}

func uniqueValueHash(v generatedValue) [2]uint64 {
	sum := sha256.Sum256([]byte(uniqueValueKey(v)))
	return [2]uint64{
		binary.LittleEndian.Uint64(sum[:8]),
		binary.LittleEndian.Uint64(sum[8:16]),
	}
}

func uniqueValueKey(v generatedValue) string {
	if len(v.fields) > 0 || len(v.elements) > 0 {
		var b bytes.Buffer
		writeEJSONValue(&b, v)
		return "d:" + b.String()
	}
	switch v.val.Kind {
	case engine.VBool:
		if v.val.Bool {
			return "b:1"
		}
		return "b:0"
	case engine.VInt:
		return "i:" + strconv.FormatInt(v.val.Int, 10)
	case engine.VFloat:
		return "f:" + strconv.FormatUint(math.Float64bits(v.val.Float), 16)
	case engine.VTimestamptz:
		return "t:" + strconv.FormatInt(v.val.Time.UnixNano(), 10)
	case engine.VBytes:
		return "x:" + string(v.val.Bytes)
	default:
		return strconv.Itoa(int(v.val.Kind)) + ":" + v.val.Str
	}
}
