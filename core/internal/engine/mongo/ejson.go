package mongo

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"strings"
	"unicode/utf16"

	"go.mongodb.org/mongo-driver/v2/bson"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// This file is the only place that converts between BSON and Extended JSON
// text (ADR 0009). Documents leave core as canonical EJSON v2; documents
// entering core from the editor must be canonical; filter, sort and
// projection may be relaxed.

// toEJSON renders a BSON document as canonical EJSON.
func toEJSON(raw bson.Raw) (string, error) {
	b, err := bson.MarshalExtJSON(raw, true, false)
	if err != nil {
		return "", fmt.Errorf("mongo: encode document: %w", err)
	}
	return string(b), nil
}

func valueToEJSON(v bson.RawValue) (string, error) {
	return encodeValueEJSON(v)
}

func encodeValueEJSON(v any) (string, error) {
	text, err := bson.MarshalExtJSON(bson.D{{Key: "v", Value: v}}, true, false)
	if err != nil {
		return "", fmt.Errorf("mongo: encode value: %w", err)
	}
	var wrap struct {
		V json.RawMessage `json:"v"`
	}
	if err := json.Unmarshal(text, &wrap); err != nil {
		return "", fmt.Errorf("mongo: encode value: %w", err)
	}
	return string(wrap.V), nil
}

func parseDocument(text string, canonical bool, input engine.Input) (bson.Raw, error) {
	if err := validateJSON(text, canonical, input); err != nil {
		return nil, err
	}
	var doc bson.D
	if err := bson.UnmarshalExtJSON([]byte(text), canonical, &doc); err != nil {
		return nil, &engine.Error{Kind: engine.KindParse, Engine: ID, Op: "parse", Input: input,
			Msg: err.Error(), Err: err}
	}
	raw, err := bson.Marshal(doc)
	if err != nil {
		return nil, &engine.Error{Kind: engine.KindParse, Engine: ID, Op: "parse", Input: input,
			Msg: err.Error(), Err: err}
	}
	return raw, nil
}

func parseValue(text string, input engine.Input) (bson.RawValue, error) {
	raw, err := parseDocument(`{"v":`+text+`}`, true, input)
	if err != nil {
		// Positions refer to the user's text, not the {"v": wrapper.
		var e *engine.Error
		if errors.As(err, &e) && e.Position >= 5 {
			e.Position -= 5
		}
		return bson.RawValue{}, err
	}
	return raw.Lookup("v"), nil
}

func validateJSON(text string, rejectNumbers bool, input engine.Input) error {
	bare, trailingOff, err := scanJSON(bytesReader(text), rejectNumbers)
	if err != nil {
		return exactSyntaxErr(text, input)
	}
	if trailingOff >= 0 {
		return syntaxErr(text, trailingOff, "unexpected data after value", input)
	}
	if bare != "" {
		return &engine.Error{Kind: engine.KindParse, Engine: ID, Op: "parse", Input: input,
			Msg: fmt.Sprintf("number %s has no type; use {\"$numberInt\":\"…\"}, {\"$numberLong\":\"…\"} or {\"$numberDouble\":\"…\"}", bare)}
	}
	return nil
}

// exactSyntaxErr decodes text again on the error path, because the token
// scanner reports an offset one byte before the bad character.
func exactSyntaxErr(text string, input engine.Input) error {
	var v json.RawMessage
	var se *json.SyntaxError
	dec := json.NewDecoder(bytesReader(text))
	err := dec.Decode(&v)
	if errors.As(err, &se) {
		return syntaxErr(text, int(se.Offset)-1, se.Error(), input)
	}
	if err == nil {
		if rest := strings.TrimLeft(text[dec.InputOffset():], " \t\r\n"); rest != "" {
			return syntaxErr(text, len(text)-len(rest), "unexpected data after value", input)
		}
	}
	return syntaxErr(text, len(text), "unexpected end of input", input)
}

func syntaxErr(text string, byteOff int, msg string, input engine.Input) *engine.Error {
	if byteOff < 0 {
		byteOff = 0
	}
	if byteOff > len(text) {
		byteOff = len(text)
	}
	return &engine.Error{Kind: engine.KindParse, Engine: ID, Op: "parse", Input: input,
		Msg: msg, Position: utf16Offset(text, byteOff)}
}

func utf16Offset(s string, byteOff int) int {
	n := 0
	for _, r := range s[:byteOff] {
		n += max(utf16.RuneLen(r), 1)
	}
	return n
}

func scanJSON(src io.Reader, checkBare bool) (bare json.Number, trailingOff int, err error) {
	dec := json.NewDecoder(src)
	dec.UseNumber()
	if err := scanJSONValue(dec, false, checkBare, &bare); err != nil {
		return "", -1, err
	}
	if _, err := dec.Token(); err == nil {
		return "", int(dec.InputOffset()), nil
	} else if !errors.Is(err, io.EOF) {
		return "", -1, fmt.Errorf("json token: %w", err)
	}
	return bare, -1, nil
}

func scanJSONValue(dec *json.Decoder, wrapped, checkBare bool, bare *json.Number) error {
	tok, err := dec.Token()
	if err != nil {
		return fmt.Errorf("json token: %w", err)
	}
	switch tok := tok.(type) {
	case json.Number:
		if checkBare && !wrapped && *bare == "" {
			*bare = tok
		}
	case json.Delim:
		switch tok {
		case '{':
			for dec.More() {
				key, err := dec.Token()
				if err != nil {
					return fmt.Errorf("json token: %w", err)
				}
				name, ok := key.(string)
				if !ok {
					return errors.New("expected string key")
				}
				if err := scanJSONValue(dec, wrapped || strings.HasPrefix(name, "$"), checkBare, bare); err != nil {
					return err
				}
			}
			if _, err := dec.Token(); err != nil {
				return fmt.Errorf("json token: %w", err)
			}
		case '[':
			for dec.More() {
				if err := scanJSONValue(dec, wrapped, checkBare, bare); err != nil {
					return err
				}
			}
			if _, err := dec.Token(); err != nil {
				return fmt.Errorf("json token: %w", err)
			}
		default:
			return errors.New("unexpected delimiter")
		}
	}
	return nil
}

// CanonicalEJSON renders a bson.D, bson.M or other document value as canonical EJSON.
func CanonicalEJSON(doc any) (string, error) {
	b, err := bson.MarshalExtJSON(doc, true, false)
	if err != nil {
		return "", fmt.Errorf("mongo: encode document: %w", err)
	}
	return string(b), nil
}

// RelaxedEJSON renders a document value as relaxed EJSON while preserving bson.D key order.
func RelaxedEJSON(doc any) (string, error) {
	b, err := bson.MarshalExtJSON(doc, false, false)
	if err != nil {
		return "", fmt.Errorf("mongo: encode document: %w", err)
	}
	return string(b), nil
}

// TranscodeEJSON changes the flavor without the editor's UTF-16 offset pass.
func TranscodeEJSON(data []byte, requireCanonical, emitCanonical bool) (string, error) {
	bare, trailingOff, err := scanJSON(bytes.NewReader(data), requireCanonical)
	if err != nil {
		return "", fmt.Errorf("mongo: invalid EJSON syntax: %w", err)
	}
	if trailingOff >= 0 {
		return "", errors.New("mongo: invalid EJSON syntax: unexpected data after value")
	}
	if bare != "" {
		return "", errors.New("mongo: canonical EJSON requires explicit BSON types for numbers")
	}
	var doc bson.D
	if err := bson.UnmarshalExtJSON(data, requireCanonical, &doc); err != nil {
		return "", errors.New("mongo: invalid EJSON document or BSON value")
	}
	b, err := bson.MarshalExtJSON(doc, emitCanonical, false)
	if err != nil {
		return "", errors.New("mongo: could not encode EJSON document")
	}
	return string(b), nil
}
