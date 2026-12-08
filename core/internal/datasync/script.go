package datasync

import (
	"context"
	"fmt"
	"strings"
	"time"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

const scriptBatchSize = 500

var maxScriptBytes = 3 << 20

// ScriptResult holds the rendered user-export sync script and its metadata.
type ScriptResult struct {
	Script   string
	ReadAt   time.Time
	Inserted uint64
	Updated  uint64
	Deleted  uint64
	Warnings []string
}

// BuildScript reads source values once and renders a dated SQL or mongosh sync script.
func BuildScript(ctx context.Context, store *datadiff.Store, pairs []datacompare.Pair, selections []*pb.SyncSelection, dir Direction, includeDeletes bool) (ScriptResult, error) {
	plan, err := BuildPlan(ctx, store, pairs, selections, dir, false)
	if err != nil {
		return ScriptResult{}, err
	}
	readAt := time.Now().UTC()
	res := ScriptResult{ReadAt: readAt, Warnings: plan.Warnings}

	allMongo := true
	for _, tp := range plan.Tables {
		if !tp.IsMongo {
			allMongo = false
			break
		}
	}
	commentPrefix := "-- "
	if allMongo {
		commentPrefix = "// "
	}

	var b strings.Builder
	fmt.Fprintf(&b, "%sQueravue data sync script — values as read at %s\n", commentPrefix, readAt.Format("15:04:05 UTC (2006-01-02)"))
	for _, w := range plan.Warnings {
		fmt.Fprintf(&b, "%sWARNING: %s\n", commentPrefix, w)
	}

	var firstSQLDialect sqldialect.Dialect
	for _, idx := range plan.InsertOrder {
		tp := plan.Tables[idx]
		if !tp.IsMongo {
			firstSQLDialect = tp.Pair.(datacompare.SQLSyncAccess).SideEndpoint(dir.ToSide()).Dialect
			break
		}
	}
	if firstSQLDialect != nil {
		b.WriteString(firstSQLDialect.Begin() + "\n")
	}

	if plan.DeferConstraints && firstSQLDialect != nil {
		if stmt := sqldialect.BuildDeferConstraints(firstSQLDialect); stmt != "" {
			b.WriteString(stmt + ";\n")
		}
	}

	for _, idx := range plan.InsertOrder {
		tp := plan.Tables[idx]
		if tp.InsertCount == 0 {
			continue
		}
		if tp.IsMongo {
			n, err := renderMongoKind(ctx, store, tp, dir, OpInsert, &b)
			if err != nil {
				return ScriptResult{}, err
			}
			res.Inserted += n
			continue
		}
		n, err := renderSQLInserts(ctx, store, tp, dir, &b)
		if err != nil {
			return ScriptResult{}, err
		}
		res.Inserted += n
	}

	for _, idx := range plan.InsertOrder {
		tp := plan.Tables[idx]
		if tp.UpdateCount == 0 {
			continue
		}
		if tp.IsMongo {
			n, err := renderMongoKind(ctx, store, tp, dir, OpUpdate, &b)
			if err != nil {
				return ScriptResult{}, err
			}
			res.Updated += n
			continue
		}
		n, err := renderSQLUpdates(ctx, store, tp, dir, &b)
		if err != nil {
			return ScriptResult{}, err
		}
		res.Updated += n
	}

	if includeDeletes {
		for _, idx := range plan.DeleteOrder {
			tp := plan.Tables[idx]
			if tp.DeleteCount == 0 {
				continue
			}
			if tp.IsMongo {
				n, err := renderMongoKind(ctx, store, tp, dir, OpDelete, &b)
				if err != nil {
					return ScriptResult{}, err
				}
				res.Deleted += n
				continue
			}
			n, err := renderSQLDeletes(ctx, store, tp, dir, &b)
			if err != nil {
				return ScriptResult{}, err
			}
			res.Deleted += n
		}
	}

	for _, idx := range plan.InsertOrder {
		tp := plan.Tables[idx]
		if tp.IsMongo || tp.InsertCount == 0 || tp.Meta.DML.Identity == sqldialect.IdentityNone {
			continue
		}
		d := tp.Pair.(datacompare.SQLSyncAccess).SideEndpoint(dir.ToSide()).Dialect
		if reset := sqldialect.BuildSequenceReset(d, tp.Meta.DML, tp.Meta.DML.IdentityCol); reset != "" {
			if err := writeScriptLine(&b, reset+";\n"); err != nil {
				return ScriptResult{}, err
			}
		}
	}

	if firstSQLDialect != nil {
		if err := writeScriptLine(&b, "COMMIT;\n"); err != nil {
			return ScriptResult{}, err
		}
	}

	res.Script = b.String()
	return res, nil
}

func writeScriptLine(b *strings.Builder, line string) error {
	b.WriteString(line)
	if b.Len() > maxScriptBytes {
		return newError(ErrInvalid, "sync script exceeds maximum export size", "narrow the selection or use ApplySync instead")
	}
	return nil
}

func renderSQLInserts(ctx context.Context, store *datadiff.Store, tp *TablePlan, dir Direction, b *strings.Builder) (uint64, error) {
	sqlPair := tp.Pair.(datacompare.SQLSyncAccess)
	d := sqlPair.SideEndpoint(dir.ToSide()).Dialect
	var count uint64
	opened := false
	err := streamTableItems(ctx, store, tp, dir, false, scriptBatchSize, func(items []PlanItem) error {
		var keys [][]string
		for _, it := range items {
			if it.Op == OpInsert {
				keys = append(keys, it.KeyTexts)
			}
		}
		if len(keys) == 0 {
			return nil
		}
		rows, err := sqlPair.Rows(ctx, dir.FromSide(), keys)
		if err != nil {
			return redactEngineErr("read source rows", err)
		}
		for _, k := range keys {
			row, ok := rows[datacompare.KeyID(k)]
			if !ok {
				continue
			}
			if !opened {
				opened = true
				if toggle := sqldialect.BuildIdentityInsertToggle(d, tp.Meta.DML, true); toggle != "" {
					b.WriteString(toggle + ";\n")
				}
			}
			cols, vals := writableColumnsFromFromSide(sqlPair, tp, dir, row)
			stmt, err := sqldialect.BuildInsert(d, tp.Meta.DML, cols, vals, true)
			if err != nil {
				return redactEngineErr("build insert", err)
			}
			if err := writeScriptLine(b, stmt.SQL+";\n"); err != nil {
				return err
			}
			count++
		}
		return nil
	})
	if opened {
		if toggle := sqldialect.BuildIdentityInsertToggle(d, tp.Meta.DML, false); toggle != "" {
			b.WriteString(toggle + ";\n")
		}
	}
	return count, err
}

func renderSQLUpdates(ctx context.Context, store *datadiff.Store, tp *TablePlan, dir Direction, b *strings.Builder) (uint64, error) {
	sqlPair := tp.Pair.(datacompare.SQLSyncAccess)
	d := sqlPair.SideEndpoint(dir.ToSide()).Dialect
	var count uint64
	err := streamTableItems(ctx, store, tp, dir, false, scriptBatchSize, func(items []PlanItem) error {
		var keys [][]string
		for _, it := range items {
			if it.Op == OpUpdate {
				keys = append(keys, it.KeyTexts)
			}
		}
		if len(keys) == 0 {
			return nil
		}
		fromRows, err := sqlPair.Rows(ctx, dir.FromSide(), keys)
		if err != nil {
			return redactEngineErr("read source rows", err)
		}
		toRows, err := sqlPair.Rows(ctx, dir.ToSide(), keys)
		if err != nil {
			return redactEngineErr("read target rows", err)
		}
		for _, k := range keys {
			fromRow, okFrom := fromRows[datacompare.KeyID(k)]
			toRow, okTo := toRows[datacompare.KeyID(k)]
			if !okFrom || !okTo {
				continue
			}
			setCols, setVals := changedWritableColumns(sqlPair, tp, dir, fromRow, toRow)
			if len(setCols) == 0 {
				continue
			}
			keyVals, err := sqlPair.KeyValues(dir.ToSide(), k)
			if err != nil {
				return err
			}
			stmt, err := sqldialect.BuildUpdate(d, tp.Meta.DML, setCols, setVals, tp.KeyCols, keyVals, true)
			if err != nil {
				return redactEngineErr("build update", err)
			}
			if err := writeScriptLine(b, stmt.SQL+";\n"); err != nil {
				return err
			}
			count++
		}
		return nil
	})
	return count, err
}

func renderSQLDeletes(ctx context.Context, store *datadiff.Store, tp *TablePlan, dir Direction, b *strings.Builder) (uint64, error) {
	sqlPair := tp.Pair.(datacompare.SQLSyncAccess)
	d := sqlPair.SideEndpoint(dir.ToSide()).Dialect
	var count uint64
	err := streamTableItems(ctx, store, tp, dir, false, scriptBatchSize, func(items []PlanItem) error {
		for _, it := range items {
			if it.Op != OpDelete {
				continue
			}
			keyVals, err := sqlPair.KeyValues(dir.ToSide(), it.KeyTexts)
			if err != nil {
				return err
			}
			stmt, err := sqldialect.BuildDelete(d, tp.Meta.DML, tp.KeyCols, keyVals, true)
			if err != nil {
				return redactEngineErr("build delete", err)
			}
			if err := writeScriptLine(b, stmt.SQL+";\n"); err != nil {
				return err
			}
			count++
		}
		return nil
	})
	return count, err
}

func renderMongoKind(ctx context.Context, store *datadiff.Store, tp *TablePlan, dir Direction, kind OpKind, b *strings.Builder) (uint64, error) {
	mp := tp.Pair.(datacompare.MongoSyncAccess)
	toEp := mp.SideEndpoint(dir.ToSide())
	collExpr := fmt.Sprintf("db.getSiblingDB(%q).getCollection(%q)", toEp.Table.GetDatabase(), toEp.Table.GetTable())
	var count uint64
	err := streamTableItems(ctx, store, tp, dir, false, scriptBatchSize, func(items []PlanItem) error {
		var keys [][]string
		for _, it := range items {
			if it.Op == kind {
				keys = append(keys, it.KeyTexts)
			}
		}
		if len(keys) == 0 {
			return nil
		}
		if kind == OpDelete {
			for _, k := range keys {
				if err := writeScriptLine(b, fmt.Sprintf("%s.deleteOne({_id: %s});\n", collExpr, k[0])); err != nil {
					return err
				}
				count++
			}
			return nil
		}
		fromDocs, err := mp.Documents(ctx, dir.FromSide(), keys)
		if err != nil {
			return redactEngineErr("read source documents", err)
		}
		var toDocs map[string]engine.Document
		if kind == OpUpdate {
			if toDocs, err = mp.Documents(ctx, dir.ToSide(), keys); err != nil {
				return redactEngineErr("read target documents", err)
			}
		}
		for _, k := range keys {
			doc, ok := fromDocs[datacompare.KeyID(k)]
			if !ok {
				continue
			}
			var toDoc engine.Document
			if toDocs != nil {
				toDoc = toDocs[datacompare.KeyID(k)]
			}
			merged, err := buildMongoReplacement(doc, toDoc, mp.Ignored(dir.FromSide()), mp.Ignored(dir.ToSide()))
			if err != nil {
				return newError(ErrInvalid, "cannot format replacement document", "")
			}
			if kind == OpInsert {
				if err := writeScriptLine(b, fmt.Sprintf("%s.insertOne(%s);\n", collExpr, merged)); err != nil {
					return err
				}
			} else {
				if err := writeScriptLine(b, fmt.Sprintf("%s.replaceOne({_id: %s}, %s);\n", collExpr, k[0], merged)); err != nil {
					return err
				}
			}
			count++
		}
		return nil
	})
	return count, err
}
