package datadiff

import (
	"encoding/json"
	"io"
	"strconv"
	"strings"
	"unicode/utf8"

	"github.com/doubledare704/queravue/core/internal/engine"
)

func appendDecimal(dst []byte, value engine.Value) ([]byte, error) {
	var number string
	switch value.Kind {
	case engine.VInt:
		number = strconv.FormatInt(value.Int, 10)
	case engine.VDecimal, engine.VText:
		number = value.Str
	case engine.VFloat:
		number = strconv.FormatFloat(value.Float, 'g', -1, 64)
	default:
		return nil, errValue
	}
	switch number {
	case "NaN":
		return append(dst, "NaN"...), nil
	case "Infinity", "+Infinity", "Inf", "+Inf":
		return append(dst, "+Inf"...), nil
	case "-Infinity", "-Inf":
		return append(dst, "-Inf"...), nil
	}
	canonical, err := normalizeNumber(number)
	if err != nil {
		return nil, err
	}
	return append(dst, canonical...), nil
}

func normalizeNumber(number string) (string, error) {
	negative := strings.HasPrefix(number, "-")
	if negative || strings.HasPrefix(number, "+") {
		number = number[1:]
	}
	var exponent int64
	if i := strings.IndexAny(number, "eE"); i >= 0 {
		var err error
		exponent, err = strconv.ParseInt(number[i+1:], 10, 32)
		if err != nil {
			return "", errValue
		}
		number = number[:i]
	}
	whole, fraction, _ := strings.Cut(number, ".")
	digits := whole + fraction
	if digits == "" || strings.Trim(digits, "0123456789") != "" {
		return "", errValue
	}
	digits = strings.TrimLeft(digits, "0")
	if digits == "" {
		return "0", nil
	}
	significant := strings.TrimRight(digits, "0")
	exponent += int64(len(digits)-len(significant)) - int64(len(fraction))
	if negative {
		significant = "-" + significant
	}
	if exponent == 0 {
		return significant, nil
	}
	return significant + "e" + strconv.FormatInt(exponent, 10), nil
}

func appendJSON(dst []byte, text string) ([]byte, error) {
	if !utf8.ValidString(text) {
		return nil, errValue
	}
	decoder := json.NewDecoder(strings.NewReader(text))
	decoder.UseNumber()
	var value any
	if decoder.Decode(&value) != nil || decoder.Decode(new(any)) != io.EOF {
		return nil, errValue
	}
	if err := normalizeJSON(&value, 0); err != nil {
		return nil, err
	}
	encoded, err := json.Marshal(value)
	if err != nil {
		return nil, errValue
	}
	return append(dst, encoded...), nil
}

func normalizeJSON(value *any, depth int) error {
	if depth > maxValueDepth {
		return errValue
	}
	switch node := (*value).(type) {
	case json.Number:
		number, err := normalizeNumber(string(node))
		if err != nil {
			return err
		}
		*value = json.Number(number)
	case []any:
		for i := range node {
			if err := normalizeJSON(&node[i], depth+1); err != nil {
				return err
			}
		}
	case map[string]any:
		for key, child := range node {
			if err := normalizeJSON(&child, depth+1); err != nil {
				return err
			}
			node[key] = child
		}
	}
	return nil
}
