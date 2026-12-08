package datadiff

import (
	"encoding/binary"
	"encoding/hex"
	"fmt"
	"strconv"
	"time"

	"github.com/google/uuid"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// KeyText decodes an encoded key into one canonical text per key column.
func KeyText(key []byte) ([]string, error) {
	var parts []string
	for len(key) > 0 {
		size, n := binary.Uvarint(key)
		rest := key[max(n, 0):]
		if n <= 0 || size == 0 || size > uint64(len(rest)) {
			return nil, errValue
		}
		text, err := partText(rest[:size])
		if err != nil {
			return nil, err
		}
		parts = append(parts, text)
		key = rest[size:]
	}
	return parts, nil
}

func partText(part []byte) (string, error) {
	payload := part[1:]
	switch engine.ValueKind(part[0]) {
	case engine.VInt, engine.VDecimal, engine.VText, engine.VJSON:
		return string(payload), nil
	case engine.VBool:
		if len(payload) != 1 || payload[0] > 1 {
			return "", errValue
		}
		return strconv.Itoa(int(payload[0])), nil
	case engine.VBytes:
		return hex.EncodeToString(payload), nil
	case engine.VUUID:
		id, err := uuid.FromBytes(payload)
		return id.String(), err
	case engine.VTimestamptz:
		seconds, n := binary.Varint(payload)
		nanos, m := binary.Varint(payload[max(n, 0):])
		if n <= 0 || m <= 0 {
			return "", errValue
		}
		return time.Unix(seconds, nanos).UTC().Format(time.RFC3339Nano), nil
	}
	return "", errValue
}

// ParseKeyValue turns key text from KeyText back into a value a query can bind.
func ParseKeyValue(text string, kind engine.ValueKind) (engine.Value, error) {
	switch kind {
	case engine.VInt:
		if n, err := strconv.ParseInt(text, 10, 64); err == nil {
			return engine.Int(n), nil
		}
		if _, err := strconv.ParseUint(text, 10, 64); err != nil {
			return engine.Value{}, fmt.Errorf("%w: integer key text", ErrInvalid)
		}
		return engine.Decimal(text), nil
	case engine.VDecimal:
		return engine.Decimal(text), nil
	case engine.VText:
		return engine.Text(text), nil
	case engine.VJSON:
		return engine.JSON(text), nil
	case engine.VBool:
		if text != "0" && text != "1" {
			return engine.Value{}, fmt.Errorf("%w: boolean key text", ErrInvalid)
		}
		return engine.Bool(text == "1"), nil
	case engine.VUUID:
		id, err := uuid.Parse(text)
		return engine.UUID(id.String()), err
	case engine.VBytes:
		raw, err := hex.DecodeString(text)
		return engine.Bytes(raw), err
	case engine.VTimestamptz:
		t, err := time.Parse(time.RFC3339Nano, text)
		return engine.Timestamptz(t), err
	}
	return engine.Value{}, fmt.Errorf("%w: key kind %d", ErrInvalid, kind)
}
