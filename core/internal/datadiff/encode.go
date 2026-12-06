// Package datadiff holds the canonical comparison and on-disk index used by data diff runs.
package datadiff

import (
	"crypto/sha256"
	"encoding/binary"
	"errors"
	"math"
	"strconv"
	"strings"
	"time"

	"github.com/google/uuid"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const maxValueDepth = 64

// WarningNaNUnsupported signals that the pair folds NaN into SQL NULL.
const WarningNaNUnsupported = "NAN_UNSUPPORTED"

var errValue = errors.New("data diff: invalid value for canonical encoding")

// Side identifies a side of a table pair.
type Side uint8

// Source and Target also index the two encodings of a column pair.
const (
	Source Side = iota
	Target
)

// Encoding defines one side’s input rules for the pair’s canonical kind.
type Encoding struct {
	Element           *Encoding
	Kind              engine.ValueKind
	TrimChar          bool
	TimeUnit          time.Duration
	FoldNaN           bool
	SQLServerWireUUID bool
}

// RowHash is the first 128 bits of SHA-256 over framed cells.
type RowHash [16]byte

// EncodeValue includes a kind byte so SQL NULL and empty payloads are distinct.
func EncodeValue(value engine.Value, encoding Encoding) ([]byte, error) {
	return appendValue(nil, value, encoding, 0)
}

// EncodeKey takes values in key order and rejects NULL key parts.
func EncodeKey(values []engine.Value, encodings []Encoding) ([]byte, error) {
	if len(values) == 0 || len(values) != len(encodings) {
		return nil, ErrKeyMissing
	}
	var dst, scratch []byte
	for i, value := range values {
		var err error
		scratch, err = appendValue(scratch[:0], value, encodings[i], 0)
		if err != nil {
			return nil, err
		}
		if scratch[0] == byte(engine.VNull) {
			return nil, ErrKeyMissing
		}
		dst = appendFrame(dst, scratch)
	}
	return dst, nil
}

// HashRow hashes cells in mapping order and excludes ignored columns.
func HashRow(values []engine.Value, encodings []Encoding) (RowHash, error) {
	if len(values) != len(encodings) {
		return RowHash{}, errValue
	}
	hash := sha256.New()
	var scratch []byte
	var length [binary.MaxVarintLen64]byte
	for i, value := range values {
		var err error
		scratch, err = appendValue(scratch[:0], value, encodings[i], 0)
		if err != nil {
			return RowHash{}, err
		}
		n := binary.PutUvarint(length[:], uint64(len(scratch)))
		_, _ = hash.Write(length[:n])
		_, _ = hash.Write(scratch)
	}
	var sum [sha256.Size]byte
	return RowHash(hash.Sum(sum[:0])[:16]), nil
}

func appendFrame(dst, value []byte) []byte {
	return append(binary.AppendUvarint(dst, uint64(len(value))), value...)
}

func appendValue(dst []byte, value engine.Value, enc Encoding, depth int) ([]byte, error) {
	if depth > maxValueDepth {
		return nil, errValue
	}
	if value.Kind == engine.VNull || (enc.Kind == engine.VFloat && enc.FoldNaN &&
		value.Kind == engine.VFloat && math.IsNaN(value.Float)) {
		return append(dst, byte(engine.VNull)), nil
	}
	dst = append(dst, byte(enc.Kind))
	switch enc.Kind {
	case engine.VBool:
		switch {
		case value.Kind == engine.VBool && value.Bool, value.Kind == engine.VInt && value.Int == 1:
			return append(dst, 1), nil
		case value.Kind == engine.VBool, value.Kind == engine.VInt && value.Int == 0:
			return append(dst, 0), nil
		}
	case engine.VInt:
		if value.Kind == engine.VInt {
			return strconv.AppendInt(dst, value.Int, 10), nil
		}
		if value.Kind == engine.VDecimal && value.Str != "" && strings.Trim(value.Str, "0123456789") == "" {
			if n, err := strconv.ParseUint(value.Str, 10, 64); err == nil {
				return strconv.AppendUint(dst, n, 10), nil
			}
		}
	case engine.VDecimal:
		return appendDecimal(dst, value)
	case engine.VFloat:
		if value.Kind == engine.VFloat {
			bits := math.Float64bits(value.Float)
			switch {
			case value.Float == 0:
				bits = 0
			case math.IsNaN(value.Float):
				bits = 0x7ff8000000000000
			}
			return binary.BigEndian.AppendUint64(dst, bits), nil
		}
	case engine.VText:
		if value.Kind == engine.VText {
			s := value.Str
			if enc.TrimChar {
				s = strings.TrimRight(s, " ")
			}
			return append(dst, s...), nil
		}
	case engine.VBytes:
		if value.Kind == engine.VBytes {
			return append(dst, value.Bytes...), nil
		}
	case engine.VTimestamptz:
		t, ok := timestamp(value)
		if ok {
			unit := enc.TimeUnit
			if unit <= 0 {
				unit = time.Microsecond
			}
			t = t.UTC().Truncate(unit)
			dst = binary.AppendVarint(dst, t.Unix())
			return binary.AppendVarint(dst, int64(t.Nanosecond())), nil
		}
	case engine.VJSON:
		if value.Kind == engine.VJSON || value.Kind == engine.VText {
			return appendJSON(dst, value.Str)
		}
	case engine.VUUID:
		return appendUUID(dst, value, enc.SQLServerWireUUID)
	case engine.VArray:
		if value.Kind == engine.VArray {
			var element []byte
			for _, item := range value.Array {
				var err error
				elementEncoding := enc
				if item.Kind != engine.VArray {
					if enc.Element != nil {
						elementEncoding = *enc.Element
					} else {
						elementEncoding.Kind = item.Kind
					}
				}
				element, err = appendValue(element[:0], item, elementEncoding, depth+1)
				if err != nil {
					return nil, err
				}
				dst = appendFrame(dst, element)
			}
			return dst, nil
		}
	}
	return nil, errValue
}

func appendUUID(dst []byte, value engine.Value, mixedEndian bool) ([]byte, error) {
	switch {
	case value.Kind == engine.VUUID || value.Kind == engine.VText:
		id, err := uuid.Parse(value.Str)
		if err == nil {
			return append(dst, id[:]...), nil
		}
	case value.Kind == engine.VBytes && len(value.Bytes) == 16:
		id := [16]byte(value.Bytes)
		if mixedEndian {
			id[0], id[1], id[2], id[3] = id[3], id[2], id[1], id[0]
			id[4], id[5] = id[5], id[4]
			id[6], id[7] = id[7], id[6]
		}
		return append(dst, id[:]...), nil
	}
	return nil, errValue
}

var timestampLayouts = []string{
	time.RFC3339Nano, "2006-01-02 15:04:05Z07:00", "2006-01-02 15:04:05-07:00:00",
	"2006-01-02T15:04:05", "2006-01-02 15:04:05", time.DateOnly,
}

func timestamp(value engine.Value) (time.Time, bool) {
	switch value.Kind {
	case engine.VTimestamptz:
		return value.Time, true
	case engine.VText:
		for _, layout := range timestampLayouts {
			if t, err := time.Parse(layout, value.Str); err == nil {
				return t, true
			}
		}
	}
	return time.Time{}, false
}
