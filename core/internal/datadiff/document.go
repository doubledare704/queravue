package datadiff

import (
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"io"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// Document is one Mongo document reduced to its key and content hash.
type Document struct {
	Key  []byte
	ID   string
	Hash RowHash
}

// HashDocument keys a document by its canonical _id and hashes the rest with ignored top-level fields removed.
func HashDocument(text string, ignored []string) (Document, error) {
	decoder := json.NewDecoder(strings.NewReader(text))
	decoder.UseNumber()
	var fields map[string]any
	if decoder.Decode(&fields) != nil || decoder.Decode(new(any)) != io.EOF {
		return Document{}, errValue
	}
	id, ok := fields["_id"]
	if !ok {
		return Document{}, ErrKeyMissing
	}
	idText, err := canonicalID(id)
	if err != nil {
		return Document{}, err
	}
	for _, name := range ignored {
		delete(fields, name)
	}
	var whole any = fields
	if err := normalizeJSON(&whole, 0); err != nil {
		return Document{}, err
	}
	canonical, err := json.Marshal(whole)
	if err != nil {
		return Document{}, errValue
	}
	sum := sha256.Sum256(canonical)
	return Document{Key: documentKey(idText), ID: idText, Hash: RowHash(sum[:16])}, nil
}

func canonicalID(id any) (string, error) {
	if err := normalizeJSON(&id, 0); err != nil {
		return "", err
	}
	text, err := json.Marshal(id)
	if err != nil {
		return "", errValue
	}
	return string(text), nil
}

func documentKey(idText string) []byte {
	return appendFrame(nil, append([]byte{byte(engine.VJSON)}, idText...))
}

// EncodeDocumentID builds the key bytes of a document from the text of its _id.
func EncodeDocumentID(text string) ([]byte, error) {
	canonical, err := CanonicalDocumentID(text)
	if err != nil {
		return nil, err
	}
	return documentKey(canonical), nil
}

// CanonicalDocumentID parses the text of an _id and returns its canonical form.
func CanonicalDocumentID(text string) (string, error) {
	decoder := json.NewDecoder(strings.NewReader(text))
	decoder.UseNumber()
	var id any
	if decoder.Decode(&id) != nil || decoder.Decode(new(any)) != io.EOF {
		return "", errValue
	}
	return canonicalID(id)
}

// FieldTexts returns the canonical JSON of each top-level field, for per-field comparison.
func FieldTexts(text string) (map[string]string, error) {
	decoder := json.NewDecoder(strings.NewReader(text))
	decoder.UseNumber()
	var fields map[string]any
	if decoder.Decode(&fields) != nil {
		return nil, fmt.Errorf("%w: document", errValue)
	}
	result := make(map[string]string, len(fields))
	for name, value := range fields {
		if err := normalizeJSON(&value, 0); err != nil {
			return nil, err
		}
		encoded, err := json.Marshal(value)
		if err != nil {
			return nil, errValue
		}
		result[name] = string(encoded)
	}
	return result, nil
}
