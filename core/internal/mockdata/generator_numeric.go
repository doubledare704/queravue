package mockdata

import (
	"encoding/binary"
	"fmt"
	"math"
	"math/big"
	"math/rand/v2"
	"strings"
	"time"

	"github.com/shopspring/decimal"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const maxDecimalScale = 38

type sequenceGenerator struct {
	nextVal int64
	step    int64
}

func (g *sequenceGenerator) next(*genContext) (generatedValue, error) {
	v := g.nextVal
	g.nextVal += g.step
	return generatedValue{val: engine.Int(v)}, nil
}

type intRangeGenerator struct {
	min int64
	max int64
	rng *rand.Rand
}

func (g *intRangeGenerator) next(*genContext) (generatedValue, error) {
	span := uint64(g.max) - uint64(g.min) //nolint:gosec // intentional unsigned modular distance
	var n uint64
	if span == math.MaxUint64 {
		n = g.rng.Uint64()
	} else {
		n = uint64(g.min) + g.rng.Uint64N(span+1) //nolint:gosec // modular two's-complement reconstruction
	}
	return generatedValue{val: engine.Int(int64(n))}, nil //nolint:gosec // exact inverse of uint64(g.min)+offset
}

type floatRangeGenerator struct {
	min float64
	max float64
	rng *rand.Rand
}

func (g *floatRangeGenerator) next(*genContext) (generatedValue, error) {
	diff := g.max - g.min
	var v float64
	if math.IsInf(diff, 0) {
		halfMin := g.min / 2
		halfMax := g.max / 2
		v = (halfMin + g.rng.Float64()*(halfMax-halfMin)) * 2
	} else {
		v = g.min + g.rng.Float64()*diff
	}
	if v >= g.max {
		v = math.Nextafter(g.max, g.min)
	}
	return generatedValue{val: engine.Float(v)}, nil
}

type decimalRangeGenerator struct {
	minInt    *big.Int
	span      *big.Int
	spanIsU64 bool
	spanU64   uint64
	scale     int32
	rng       *rand.Rand
}

func newDecimalRangeGenerator(seed uint64, target TargetRef, targetKey, colPath string, r DecimalRangeRule) (colGenerator, bool, error) {
	if r.Scale > maxDecimalScale {
		return nil, false, parseErr(&target, colPath, fmt.Sprintf("decimal_range scale %d exceeds max %d", r.Scale, maxDecimalScale))
	}
	minDec, err := decimal.NewFromString(strings.TrimSpace(r.Min))
	if err != nil {
		return nil, false, parseErr(&target, colPath, fmt.Sprintf("invalid decimal_range min %q", r.Min))
	}
	maxDec, err := decimal.NewFromString(strings.TrimSpace(r.Max))
	if err != nil {
		return nil, false, parseErr(&target, colPath, fmt.Sprintf("invalid decimal_range max %q", r.Max))
	}
	if minDec.GreaterThan(maxDec) {
		return nil, false, parseErr(&target, colPath, fmt.Sprintf("decimal_range min (%s) > max (%s)", r.Min, r.Max))
	}
	scale := int32(r.Scale)
	minInt := minDec.Shift(scale).Ceil().BigInt()
	maxInt := maxDec.Shift(scale).Floor().BigInt()
	if minInt.Cmp(maxInt) > 0 {
		return nil, false, parseErr(&target, colPath, "decimal_range contains no representable value at requested scale")
	}
	span := new(big.Int).Sub(maxInt, minInt)
	g := &decimalRangeGenerator{
		minInt:    minInt,
		span:      span,
		spanIsU64: span.IsUint64() && span.Uint64() < math.MaxUint64,
		scale:     scale,
		rng:       deriveRNG(seed, targetKey, colPath, "decimal_range"),
	}
	if g.spanIsU64 {
		g.spanU64 = span.Uint64() + 1
	}
	return g, false, nil
}

func (g *decimalRangeGenerator) next(*genContext) (generatedValue, error) {
	var offset *big.Int
	if g.spanIsU64 {
		offset = new(big.Int).SetUint64(g.rng.Uint64N(g.spanU64))
	} else {
		limit := new(big.Int).Add(g.span, big.NewInt(1))
		offset = randBigIntN(g.rng, limit)
	}
	val := new(big.Int).Add(g.minInt, offset)
	return generatedValue{val: engine.Decimal(decimal.NewFromBigInt(val, -g.scale).StringFixed(g.scale))}, nil
}

func randBigIntN(rng *rand.Rand, limit *big.Int) *big.Int {
	if limit.Sign() <= 0 {
		return big.NewInt(0)
	}
	bitLen := limit.BitLen()
	byteLen := (bitLen + 7) / 8
	buf := make([]byte, byteLen)
	topBits := bitLen % 8
	mask := byte(0xff)
	if topBits != 0 {
		mask = byte((1 << topBits) - 1)
	}
	candidate := new(big.Int)
	var chunk [8]byte
	for {
		for i := 0; i < byteLen; i += 8 {
			binary.LittleEndian.PutUint64(chunk[:], rng.Uint64())
			copy(buf[i:], chunk[:])
		}
		buf[0] &= mask
		candidate.SetBytes(buf)
		if candidate.Cmp(limit) < 0 {
			return candidate
		}
	}
}

type timeRangeGenerator struct {
	fromMs   int64
	toMs     int64
	dateOnly bool
	rng      *rand.Rand
}

func (g *timeRangeGenerator) next(*genContext) (generatedValue, error) {
	span := uint64(g.toMs) - uint64(g.fromMs) //nolint:gosec // intentional unsigned modular distance
	var ms uint64
	if span == math.MaxUint64 {
		ms = g.rng.Uint64()
	} else {
		ms = uint64(g.fromMs) + g.rng.Uint64N(span+1) //nolint:gosec // modular two's-complement reconstruction
	}
	t := time.UnixMilli(int64(ms)).UTC() //nolint:gosec // exact inverse of uint64(g.fromMs)+offset
	if g.dateOnly {
		t = t.Truncate(24 * time.Hour)
	}
	return generatedValue{val: engine.Timestamptz(t)}, nil
}
