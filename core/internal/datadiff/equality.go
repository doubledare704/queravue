package datadiff

import (
	"bytes"
	"math"
	"math/big"
	"strconv"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// Equal uses both cells because absolute tolerance is not transitive.
func (column ColumnPair) Equal(source, target engine.Value) (bool, error) {
	a, err := EncodeValue(source, column.Encodings[Source])
	if err != nil {
		return false, err
	}
	b, err := EncodeValue(target, column.Encodings[Target])
	if err != nil {
		return false, err
	}
	if bytes.Equal(a, b) {
		return true, nil
	}
	if column.Tolerance == 0 || a[0] != b[0] {
		return false, nil
	}
	switch engine.ValueKind(a[0]) {
	case engine.VFloat:
		return math.Abs(source.Float-target.Float) <= column.Tolerance, nil
	case engine.VDecimal, engine.VInt:
		if nonFiniteDecimal(a[1:]) || nonFiniteDecimal(b[1:]) {
			return false, nil
		}
		left, ok := toleranceNumber(string(a[1:]))
		right, okRight := toleranceNumber(string(b[1:]))
		limit, okLimit := toleranceNumber(strconv.FormatFloat(column.Tolerance, 'g', -1, 64))
		if !ok || !okRight || !okLimit {
			return false, errValue
		}
		left.Sub(left, right).Abs(left)
		return left.Cmp(limit) <= 0, nil
	default:
		return false, nil
	}
}

func toleranceNumber(number string) (*big.Rat, bool) {
	// PostgreSQL numeric has at most 131072 digits before the decimal point.
	if _, exponent, ok := strings.Cut(number, "e"); ok {
		n, err := strconv.Atoi(exponent)
		if err != nil || n < -131072 || n > 131072 {
			return nil, false
		}
	}
	return new(big.Rat).SetString(number)
}

func nonFiniteDecimal(value []byte) bool {
	switch string(value) {
	case "NaN", "+Inf", "-Inf":
		return true
	default:
		return false
	}
}
