package datasync

import (
	"encoding/json"
	"fmt"
	"slices"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/engine"
)

func indexColumns(names []string) map[string]int {
	idx := make(map[string]int, len(names))
	for i, n := range names {
		idx[n] = i
	}
	return idx
}

func changedWritableColumns(sqlPair datacompare.SQLSyncAccess, tp *TablePlan, dir Direction, fromRow, toRow datacompare.Row) ([]string, []engine.Value) {
	var srcRow, dstRow datacompare.Row
	if dir == SourceToTarget {
		srcRow, dstRow = fromRow, toRow
	} else {
		srcRow, dstRow = toRow, fromRow
	}
	diffSrc, diffDst := sqlPair.Differing(srcRow, dstRow)
	diffSet := make(map[string]bool)
	if dir == SourceToTarget {
		for _, n := range diffDst {
			diffSet[n] = true
		}
	} else {
		for _, n := range diffSrc {
			diffSet[n] = true
		}
	}

	resolved := sqlPair.Resolved()
	fromIdx := indexColumns(fromRow.Names)
	var setCols []string
	var setVals []engine.Value
	for _, col := range resolved.Columns {
		toCol := colForSide(col, dir.ToSide())
		if tp.Meta.GeneratedCols[toCol] || !diffSet[toCol] {
			continue
		}
		fromCol := colForSide(col, dir.FromSide())
		if j, ok := fromIdx[fromCol]; ok && j < len(fromRow.Values) {
			setCols = append(setCols, toCol)
			setVals = append(setVals, fromRow.Values[j])
		}
	}
	return setCols, setVals
}

func writableColumnsFromFromSide(sqlPair datacompare.SQLSyncAccess, tp *TablePlan, dir Direction, fromRow datacompare.Row) ([]string, []engine.Value) {
	resolved := sqlPair.Resolved()
	fromIdx := indexColumns(fromRow.Names)
	var cols []string
	var vals []engine.Value
	for _, col := range resolved.Columns {
		toCol := colForSide(col, dir.ToSide())
		if tp.Meta.GeneratedCols[toCol] {
			continue
		}
		fromCol := colForSide(col, dir.FromSide())
		if j, ok := fromIdx[fromCol]; ok && j < len(fromRow.Values) {
			cols = append(cols, toCol)
			vals = append(vals, fromRow.Values[j])
		}
	}
	return cols, vals
}

// buildMongoReplacement builds a replacement EJSON document from fromDoc, stripping ignored from-side fields
// and preserving any ignored target-side fields present on toDoc.
func buildMongoReplacement(fromDoc, toDoc engine.Document, ignoredFrom, ignoredTo []string) (engine.Document, error) {
	var srcFields map[string]any
	if err := json.Unmarshal([]byte(fromDoc), &srcFields); err != nil {
		return "", fmt.Errorf("parse source document: %w", err)
	}
	for _, k := range ignoredFrom {
		delete(srcFields, k)
	}
	if toDoc != "" && len(ignoredTo) > 0 {
		var dstFields map[string]any
		if err := json.Unmarshal([]byte(toDoc), &dstFields); err != nil {
			return "", fmt.Errorf("parse target document: %w", err)
		}
		for _, k := range ignoredTo {
			if v, ok := dstFields[k]; ok && !slices.Contains(ignoredFrom, k) {
				if _, exists := srcFields[k]; !exists {
					srcFields[k] = v
				}
			}
		}
	}
	out, err := json.Marshal(srcFields)
	if err != nil {
		return "", fmt.Errorf("encode replacement document: %w", err)
	}
	return engine.Document(out), nil
}
