package datasync

import (
	"context"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

const (
	defaultBatchSize = 1000
	maxConflictKeys  = 100
)

// ApplyOptions controls Apply execution.
type ApplyOptions struct {
	Direction      Direction
	DryRun         bool
	IncludeDeletes bool
	Confirmed      bool
	BatchSize      uint32
}

// ApplyResult summarizes committed counts and skipped conflicts.
type ApplyResult struct {
	Inserted     uint64
	Updated      uint64
	Deleted      uint64
	Conflicts    uint64
	ConflictKeys [][]string
	Total        uint64
}

func (r *ApplyResult) recordConflict(key []string) {
	r.Conflicts++
	if len(r.ConflictKeys) < maxConflictKeys {
		cp := make([]string, len(key))
		copy(cp, key)
		r.ConflictKeys = append(r.ConflictKeys, cp)
	}
}

func (r *ApplyResult) committed() uint64 {
	return r.Inserted + r.Updated + r.Deleted
}

// ProgressFunc is called after each committed batch.
type ProgressFunc func(committed, total uint64) error

// Apply executes the sync plan in batched transactions and supports resume via store's applied_rows.
func Apply(ctx context.Context, store *datadiff.Store, pairs []datacompare.Pair, selections []*pb.SyncSelection, opts ApplyOptions, onProgress ProgressFunc) (ApplyResult, error) {
	plan, err := BuildPlan(ctx, store, pairs, selections, opts.Direction, true)
	if err != nil {
		return ApplyResult{}, err
	}
	if err := checkApplyPolicy(plan, opts); err != nil {
		return ApplyResult{}, err
	}
	totalRows := plan.TotalInserts + plan.TotalUpdates
	var totalDeletes uint64
	if opts.IncludeDeletes {
		totalDeletes = plan.TotalDeletes
		totalRows += totalDeletes
	}
	if opts.DryRun {
		return ApplyResult{
			Inserted: plan.TotalInserts,
			Updated:  plan.TotalUpdates,
			Deleted:  totalDeletes,
			Total:    totalRows,
		}, nil
	}
	batchSize := int(opts.BatchSize)
	if batchSize <= 0 {
		batchSize = defaultBatchSize
	}
	res := ApplyResult{Total: totalRows}
	if res.Total == 0 {
		return res, nil
	}

	insertedTables := make(map[int]bool)

	if plan.DeferConstraints && len(plan.CycleTables) > 1 {
		if err := applyDeferredCycleInserts(ctx, store, plan, batchSize, &res, insertedTables, onProgress); err != nil {
			return res, err
		}
	}

	for _, idx := range plan.InsertOrder {
		tp := plan.Tables[idx]
		if tp.InsertCount == 0 && tp.UpdateCount == 0 {
			continue
		}
		skipInserts := plan.DeferConstraints && len(plan.CycleTables) > 1 && plan.CycleTables[idx]
		if tp.IsMongo {
			if err := applyMongoTable(ctx, store, tp, opts.Direction, false, skipInserts, batchSize, &res, onProgress); err != nil {
				return res, err
			}
		} else {
			hadInsert, err := applySQLTable(ctx, store, tp, opts.Direction, false, skipInserts, plan.DeferConstraints && plan.CycleTables[idx], batchSize, &res, onProgress)
			if hadInsert {
				insertedTables[idx] = true
			}
			if err != nil {
				return res, err
			}
		}
	}

	if opts.IncludeDeletes {
		for _, idx := range plan.DeleteOrder {
			tp := plan.Tables[idx]
			if tp.DeleteCount == 0 {
				continue
			}
			if tp.IsMongo {
				if err := applyMongoTable(ctx, store, tp, opts.Direction, true, false, batchSize, &res, onProgress); err != nil {
					return res, err
				}
			} else {
				if _, err := applySQLTable(ctx, store, tp, opts.Direction, true, false, plan.DeferConstraints && plan.CycleTables[idx], batchSize, &res, onProgress); err != nil {
					return res, err
				}
			}
		}
	}

	for _, idx := range plan.InsertOrder {
		if !insertedTables[idx] {
			continue
		}
		tp := plan.Tables[idx]
		if tp.IsMongo || tp.Meta.DML.Identity == sqldialect.IdentityNone {
			continue
		}
		if err := resetTargetSequence(ctx, tp, opts.Direction); err != nil {
			return res, err
		}
	}
	return res, nil
}

func checkApplyPolicy(plan *Plan, opts ApplyOptions) error {
	if !opts.IncludeDeletes {
		for _, tp := range plan.Tables {
			if tp.ExplicitDeleteSelected {
				return newError(ErrConfirmationRequired, "sync selection explicitly requests target deletes", "set include_deletes=true to allow deleting rows")
			}
		}
	}
	if opts.DryRun {
		return nil
	}
	if opts.IncludeDeletes && plan.TotalDeletes > 0 && !opts.Confirmed {
		return newError(ErrConfirmationRequired, "deleting target rows requires confirmation", "confirm the sync before applying")
	}
	for _, tp := range plan.Tables {
		var prod bool
		if tp.IsMongo {
			prod = tp.Pair.(datacompare.MongoSyncAccess).SideEndpoint(opts.Direction.ToSide()).Production
		} else {
			prod = tp.Pair.(datacompare.SQLSyncAccess).SideEndpoint(opts.Direction.ToSide()).Production
		}
		if prod && !opts.Confirmed {
			return newError(ErrConfirmationRequired, "target connection is marked production; confirmation is required", "confirm the sync before applying")
		}
	}
	return nil
}

func expectedHashes(it PlanItem, dir Direction) (fromHash, toHash datadiff.RowHash, hasFrom, hasTo bool) {
	if dir == SourceToTarget {
		return it.SourceHash, it.TargetHash, it.HasSource, it.HasTarget
	}
	return it.TargetHash, it.SourceHash, it.HasTarget, it.HasSource
}
