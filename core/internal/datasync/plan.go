package datasync

import (
	"context"
	"fmt"
	"slices"
	"strings"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

// Direction says which side receives writes.
type Direction int

// Sync directions.
const (
	SourceToTarget Direction = 1
	TargetToSource Direction = 2
)

// DirectionFromProto converts a proto SyncDirection, defaulting unspecified to SourceToTarget.
func DirectionFromProto(d pb.SyncDirection) Direction {
	if d == pb.SyncDirection_SYNC_DIRECTION_TARGET_TO_SOURCE {
		return TargetToSource
	}
	return SourceToTarget
}

// FromSide returns the side read from.
func (d Direction) FromSide() datadiff.Side {
	if d == TargetToSource {
		return datadiff.Target
	}
	return datadiff.Source
}

// ToSide returns the side written to.
func (d Direction) ToSide() datadiff.Side {
	if d == TargetToSource {
		return datadiff.Source
	}
	return datadiff.Target
}

// OpKind is one row-level sync action.
type OpKind int

// Row-level sync operation kinds.
const (
	OpInsert OpKind = iota + 1
	OpUpdate
	OpDelete
)

// PlanItem is one planned row change; it stores keys and stored hashes, never row values.
type PlanItem struct {
	KeyBytes   []byte
	KeyTexts   []string
	Op         OpKind
	SourceHash datadiff.RowHash
	TargetHash datadiff.RowHash
	HasSource  bool
	HasTarget  bool
}

// TablePlan holds the metadata and selection for one table pair in a sync plan.
type TablePlan struct {
	PairIndex              uint32
	Pair                   datacompare.Pair
	Selection              *pb.SyncSelection
	Meta                   TableMeta
	IsMongo                bool
	ExplicitDeleteSelected bool
	InsertCount            uint64
	UpdateCount            uint64
	DeleteCount            uint64
	WritableCols           []string
	KeyCols                []string
	// ExplicitItems is populated only when Selection.Keys is non-empty.
	ExplicitItems []PlanItem
}

// Plan describes a validated, FK-ordered data sync across selected table pairs.
type Plan struct {
	Direction        Direction
	Tables           []*TablePlan
	InsertOrder      []int
	DeleteOrder      []int
	CycleTables      map[int]bool
	HasCycle         bool
	DeferConstraints bool
	Warnings         []string
	TotalInserts     uint64
	TotalUpdates     uint64
	TotalDeletes     uint64
}

// TotalRows returns the total number of planned row operations.
func (p *Plan) TotalRows() uint64 {
	return p.TotalInserts + p.TotalUpdates + p.TotalDeletes
}

// BuildPlan validates the selection, inspects target metadata, orders tables by target FKs, and counts operations.
func BuildPlan(ctx context.Context, store *datadiff.Store, pairs []datacompare.Pair, selections []*pb.SyncSelection, dir Direction, skipApplied bool) (*Plan, error) {
	if len(selections) == 0 {
		return nil, newError(ErrInvalid, "no sync selections provided", "")
	}
	plan := &Plan{Direction: dir, CycleTables: make(map[int]bool)}
	seenPair := make(map[uint32]bool)

	for _, sel := range selections {
		idx := sel.GetPair()
		if int(idx) >= len(pairs) {
			return nil, newError(ErrInvalid, fmt.Sprintf("pair index %d out of range", idx), "")
		}
		if seenPair[idx] {
			return nil, newError(ErrInvalid, fmt.Sprintf("duplicate selection for pair %d", idx), "")
		}
		seenPair[idx] = true

		tp, err := buildTablePlan(ctx, store, pairs[idx], sel, dir, skipApplied)
		if err != nil {
			return nil, err
		}
		plan.Tables = append(plan.Tables, tp)
		plan.TotalInserts += tp.InsertCount
		plan.TotalUpdates += tp.UpdateCount
		plan.TotalDeletes += tp.DeleteCount
	}

	if err := validateTargets(plan); err != nil {
		return nil, err
	}
	orderTablesByFK(plan)
	collectPlanWarnings(plan)
	return plan, nil
}

func buildTablePlan(ctx context.Context, store *datadiff.Store, pair datacompare.Pair, sel *pb.SyncSelection, dir Direction, skipApplied bool) (*TablePlan, error) {
	tp := &TablePlan{PairIndex: sel.GetPair(), Pair: pair, Selection: sel}
	toSide := dir.ToSide()

	if sqlPair, ok := pair.(datacompare.SQLSyncAccess); ok {
		resolved := sqlPair.Resolved()
		mappedTarget := make(map[string]bool, len(resolved.Columns))
		for _, c := range resolved.Columns {
			mappedTarget[colForSide(c, toSide)] = true
		}
		meta, err := InspectTargetSQL(ctx, sqlPair.SideEndpoint(toSide), mappedTarget)
		if err != nil {
			return nil, err
		}
		tp.Meta = meta
		for _, k := range resolved.Key {
			tp.KeyCols = append(tp.KeyCols, colForSide(k, toSide))
		}
		for _, c := range resolved.Columns {
			name := colForSide(c, toSide)
			if !meta.GeneratedCols[name] {
				tp.WritableCols = append(tp.WritableCols, name)
			}
		}
	} else if _, ok := pair.(datacompare.MongoSyncAccess); ok {
		tp.IsMongo = true
	} else {
		return nil, newError(ErrUnsupported, "unsupported pair type for sync", "")
	}

	if len(sel.GetKeys()) > 0 {
		if err := populateExplicitItems(ctx, store, tp, sel, dir, skipApplied); err != nil {
			return nil, err
		}
		tp.ExplicitDeleteSelected = tp.DeleteCount > 0
		return tp, nil
	}
	tp.ExplicitDeleteSelected = explicitDeleteInKinds(sel.GetKinds(), dir)
	if err := countSelectionFromStore(ctx, store, tp, sel, dir, skipApplied); err != nil {
		return nil, err
	}
	return tp, nil
}

func colForSide(c datadiff.ColumnPair, side datadiff.Side) string {
	if side == datadiff.Source {
		return c.Source
	}
	return c.Target
}

func opForDiffKind(kind int, dir Direction) (OpKind, bool) {
	switch kind {
	case datadiff.KindChanged:
		return OpUpdate, true
	case datadiff.KindOnlySource:
		if dir == TargetToSource {
			return OpDelete, true
		}
		return OpInsert, true
	case datadiff.KindOnlyTarget:
		if dir == TargetToSource {
			return OpInsert, true
		}
		return OpDelete, true
	default:
		return 0, false
	}
}

func explicitDeleteInKinds(kinds []pb.DiffRowKind, dir Direction) bool {
	deleteKind := pb.DiffRowKind_DIFF_ROW_KIND_ONLY_TARGET
	if dir == TargetToSource {
		deleteKind = pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE
	}
	hasWildcard := false
	hasDelete := false
	for _, k := range kinds {
		if k == pb.DiffRowKind_DIFF_ROW_KIND_UNSPECIFIED {
			hasWildcard = true
		}
		if k == deleteKind {
			hasDelete = true
		}
	}
	return hasDelete && !hasWildcard
}

func allowedDiffKinds(sel *pb.SyncSelection) map[int]bool {
	out := make(map[int]bool)
	for _, k := range sel.GetKinds() {
		switch k {
		case pb.DiffRowKind_DIFF_ROW_KIND_UNSPECIFIED:
			out[datadiff.KindOnlySource] = true
			out[datadiff.KindOnlyTarget] = true
			out[datadiff.KindChanged] = true
		case pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE:
			out[datadiff.KindOnlySource] = true
		case pb.DiffRowKind_DIFF_ROW_KIND_ONLY_TARGET:
			out[datadiff.KindOnlyTarget] = true
		case pb.DiffRowKind_DIFF_ROW_KIND_CHANGED:
			out[datadiff.KindChanged] = true
		}
	}
	return out
}

func populateExplicitItems(ctx context.Context, store *datadiff.Store, tp *TablePlan, sel *pb.SyncSelection, dir Direction, skipApplied bool) error {
	allowed := allowedDiffKinds(sel)
	rawKeys := make([][]byte, 0, len(sel.GetKeys()))
	entries := make([]datadiff.DiffEntry, 0, len(sel.GetKeys()))
	texts := make([][]string, 0, len(sel.GetKeys()))

	for _, kv := range sel.GetKeys() {
		encoded, err := tp.Pair.EncodeKey(kv.GetValues())
		if err != nil {
			return newError(ErrInvalid, "invalid key in sync selection", "")
		}
		entry, found, err := store.LookupDiffEntry(ctx, tp.PairIndex, encoded)
		if err != nil {
			return err
		}
		if !found {
			continue
		}
		if len(allowed) > 0 && !allowed[entry.Kind] {
			continue
		}
		rawKeys = append(rawKeys, encoded)
		entries = append(entries, entry)
		texts = append(texts, kv.GetValues())
	}

	var applied map[string]bool
	if skipApplied && len(rawKeys) > 0 {
		var err error
		applied, err = store.AppliedSet(ctx, tp.PairIndex, int(dir), rawKeys)
		if err != nil {
			return err
		}
	}

	for i, entry := range entries {
		if applied[string(entry.Key)] {
			continue
		}
		op, ok := opForDiffKind(entry.Kind, dir)
		if !ok {
			continue
		}
		tp.ExplicitItems = append(tp.ExplicitItems, PlanItem{
			KeyBytes:   entry.Key,
			KeyTexts:   texts[i],
			Op:         op,
			SourceHash: entry.SourceHash,
			TargetHash: entry.TargetHash,
			HasSource:  entry.HasSource,
			HasTarget:  entry.HasTarget,
		})
		switch op {
		case OpInsert:
			tp.InsertCount++
		case OpUpdate:
			tp.UpdateCount++
		case OpDelete:
			tp.DeleteCount++
		}
	}
	return nil
}

func countSelectionFromStore(ctx context.Context, store *datadiff.Store, tp *TablePlan, sel *pb.SyncSelection, dir Direction, skipApplied bool) error {
	allowed := allowedDiffKinds(sel)
	if len(allowed) == 0 {
		return nil
	}
	var after *datadiff.DiffRow
	const pageSize = 1000
	for {
		rows, err := store.ListDiff(ctx, datadiff.ListQuery{Pair: tp.PairIndex, After: after, Limit: pageSize})
		if err != nil {
			return err
		}
		if len(rows) == 0 {
			break
		}
		after = &rows[len(rows)-1]
		var keys [][]byte
		if skipApplied {
			for _, r := range rows {
				if allowed[r.Kind] {
					keys = append(keys, r.Key)
				}
			}
		}
		var applied map[string]bool
		if skipApplied && len(keys) > 0 {
			applied, err = store.AppliedSet(ctx, tp.PairIndex, int(dir), keys)
			if err != nil {
				return err
			}
		}
		for _, r := range rows {
			if !allowed[r.Kind] || applied[string(r.Key)] {
				continue
			}
			op, ok := opForDiffKind(r.Kind, dir)
			if !ok {
				continue
			}
			switch op {
			case OpInsert:
				tp.InsertCount++
			case OpUpdate:
				tp.UpdateCount++
			case OpDelete:
				tp.DeleteCount++
			}
		}
	}
	return nil
}

func validateTargets(plan *Plan) error {
	for _, tp := range plan.Tables {
		if tp.IsMongo {
			continue
		}
		sqlPair := tp.Pair.(datacompare.SQLSyncAccess)
		d := sqlPair.SideEndpoint(plan.Direction.ToSide()).Dialect
		if d.ID() == "clickhouse" {
			return newError(ErrUnsupported, "ClickHouse is compare-only; row-level sync is not supported", "")
		}
		if tp.InsertCount > 0 {
			if d.ID() == "oracle" && tp.Meta.DML.Identity == sqldialect.IdentityAlways {
				col := tp.Meta.DML.IdentityCol
				if col == "" {
					col = "id"
				}
				return newError(ErrUnsupported,
					fmt.Sprintf("Oracle GENERATED ALWAYS AS IDENTITY column %q on %s cannot be inserted explicitly", col, tp.Meta.DML.Table),
					fmt.Sprintf("ALTER TABLE %s MODIFY (%s GENERATED BY DEFAULT AS IDENTITY)", d.QualifyTable(tp.Meta.DML.Schema, tp.Meta.DML.Table), d.QuoteIdent(col)),
				)
			}
			if len(tp.Meta.MissingNotNullCols) > 0 {
				return newError(ErrInvalid,
					fmt.Sprintf("target table %s has NOT NULL column(s) without default that are not in the pair: %s", tp.Meta.DML.Table, strings.Join(tp.Meta.MissingNotNullCols, ", ")),
					"map or add defaults to those columns before syncing",
				)
			}
		}
	}
	return nil
}

func tableKey(schema, table string) string {
	return strings.ToLower(schema) + "." + strings.ToLower(table)
}

func orderTablesByFK(plan *Plan) {
	n := len(plan.Tables)
	if n == 0 {
		return
	}
	byKey := make(map[string]int, n)
	byName := make(map[string]int, n)
	for i, tp := range plan.Tables {
		if tp.IsMongo {
			continue
		}
		byKey[tableKey(tp.Meta.DML.Schema, tp.Meta.DML.Table)] = i
		byName[strings.ToLower(tp.Meta.DML.Table)] = i
	}

	indeg := make([]int, n)
	children := make([][]int, n)
	seenEdge := make(map[[2]int]bool)

	for childIdx, tp := range plan.Tables {
		if tp.IsMongo {
			continue
		}
		for _, fk := range tp.Meta.Details.ForeignKeys {
			parentIdx, ok := byKey[tableKey(fk.ReferencedSchema, fk.ReferencedTable)]
			if !ok {
				parentIdx, ok = byName[strings.ToLower(fk.ReferencedTable)]
			}
			if !ok {
				continue
			}
			if parentIdx == childIdx {
				plan.HasCycle = true
				plan.CycleTables[childIdx] = true
				continue
			}
			edge := [2]int{parentIdx, childIdx}
			if !seenEdge[edge] {
				seenEdge[edge] = true
				indeg[childIdx]++
				children[parentIdx] = append(children[parentIdx], childIdx)
			}
		}
	}

	var queue []int
	for i := range n {
		if indeg[i] == 0 {
			queue = append(queue, i)
		}
	}
	visited := make([]bool, n)
	for len(queue) > 0 {
		cur := queue[0]
		queue = queue[1:]
		visited[cur] = true
		plan.InsertOrder = append(plan.InsertOrder, cur)
		for _, ch := range children[cur] {
			indeg[ch]--
			if indeg[ch] == 0 {
				queue = append(queue, ch)
			}
		}
	}

	if len(plan.InsertOrder) < n {
		plan.HasCycle = true
		for i := range n {
			if !visited[i] {
				plan.CycleTables[i] = true
				plan.InsertOrder = append(plan.InsertOrder, i)
			}
		}
	}

	plan.DeleteOrder = slices.Clone(plan.InsertOrder)
	slices.Reverse(plan.DeleteOrder)

	if plan.HasCycle {
		plan.DeferConstraints = true
		for idx := range plan.CycleTables {
			tp := plan.Tables[idx]
			if tp.IsMongo {
				continue
			}
			d := tp.Pair.(datacompare.SQLSyncAccess).SideEndpoint(plan.Direction.ToSide()).Dialect
			if sqldialect.BuildDeferConstraints(d) == "" || hasNonDeferrableCycleFK(tp, plan.CycleTables, byKey, byName) {
				plan.DeferConstraints = false
				break
			}
		}
	}
}

func hasNonDeferrableCycleFK(tp *TablePlan, cycleTables map[int]bool, byKey, byName map[string]int) bool {
	for _, fk := range tp.Meta.Details.ForeignKeys {
		parentIdx, ok := byKey[tableKey(fk.ReferencedSchema, fk.ReferencedTable)]
		if !ok {
			parentIdx, ok = byName[strings.ToLower(fk.ReferencedTable)]
		}
		if ok && cycleTables[parentIdx] && tp.Meta.NonDeferrableFKs[strings.ToLower(fk.Name)] {
			return true
		}
	}
	return false
}

func collectPlanWarnings(plan *Plan) {
	if plan.HasCycle {
		if plan.DeferConstraints {
			plan.Warnings = append(plan.Warnings, "foreign key cycle detected; running with deferred constraints")
		} else {
			plan.Warnings = append(plan.Warnings, "foreign key cycle detected; target dialect cannot defer these constraints, so cycle edges may fail")
		}
	}
	for _, tp := range plan.Tables {
		if len(tp.Meta.GeneratedList) > 0 {
			plan.Warnings = append(plan.Warnings, fmt.Sprintf("table %s: skipped generated column(s): %s", tp.Meta.DML.Table, strings.Join(tp.Meta.GeneratedList, ", ")))
		}
		if !tp.IsMongo && tp.InsertCount > 0 && tp.Meta.DML.Identity != sqldialect.IdentityNone {
			d := tp.Pair.(datacompare.SQLSyncAccess).SideEndpoint(plan.Direction.ToSide()).Dialect
			if sqldialect.BuildSequenceReset(d, tp.Meta.DML, tp.Meta.DML.IdentityCol) == "" && d.ID() != "mysql" && d.ID() != "sqlite" {
				plan.Warnings = append(plan.Warnings, fmt.Sprintf("table %s: sequence/identity column %q will not be automatically reset on %s", tp.Meta.DML.Table, tp.Meta.DML.IdentityCol, d.ID()))
			}
		}
	}
}
