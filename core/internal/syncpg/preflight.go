package syncpg

import (
	"context"
	"fmt"
	"log/slog"
	"time"

	"github.com/jackc/pgx/v5"

	"github.com/doubledare704/queravue/core/internal/changesource"
	"github.com/doubledare704/queravue/core/internal/connections"
	"github.com/doubledare704/queravue/core/internal/engine/postgres/logical"
	"github.com/doubledare704/queravue/core/internal/sqldialect"
)

const cleanupTimeout = 2 * time.Second

// PreflightRequest describes a sync preflight check.
type PreflightRequest struct {
	SourceConnID string
	TargetConnID string
	Tables       []changesource.Table
	Mapping      []TablePair
	OwnedHandles []string
	JobID        string
}

// PreflightResponse summarizes all source, target, and mapping checks.
type PreflightResponse struct {
	Checks     []changesource.Check
	Orphans    []logical.OrphanSlot
	WillCreate []string
	Failure    *PreflightFailure
}

// Preflight runs PostgreSQL source and target checks without mutating either server.
func Preflight(ctx context.Context, conns *connections.Service, req PreflightRequest, log *slog.Logger) (PreflightResponse, error) {
	if req.SourceConnID == "" || req.TargetConnID == "" {
		return PreflightResponse{
			Failure: &PreflightFailure{
				Kind:    ErrKindInvalid,
				Message: "source_connection_id and target_connection_id are required",
			},
		}, nil
	}
	pairs := normalizePairs(req.Tables, req.Mapping)
	if len(pairs) == 0 {
		return PreflightResponse{
			Failure: &PreflightFailure{
				Kind:    ErrKindInvalid,
				Message: "at least one table is required",
			},
		}, nil
	}

	srcTables := make([]changesource.Table, len(pairs))
	for i, p := range pairs {
		srcTables[i] = p.Source
	}

	src, err := logical.Open(ctx, conns, req.SourceConnID, req.OwnedHandles, log)
	if err != nil {
		return PreflightResponse{}, err
	}
	defer func() {
		cctx, cancel := context.WithTimeout(context.Background(), cleanupTimeout)
		defer cancel()
		_ = src.Close(cctx)
	}()

	handle := logical.SlotName(req.JobID)
	spec := changesource.Spec{Handle: handle, Tables: srcTables}
	srcRes, err := src.PreflightDetailed(ctx, spec, req.OwnedHandles)
	if err != nil {
		return PreflightResponse{}, err
	}

	resp := PreflightResponse{
		Checks:     srcRes.Report.Checks,
		Orphans:    srcRes.Orphans,
		WillCreate: srcRes.Report.WillCreate,
	}

	srcConn, err := src.OpenSQLConn(ctx)
	if err != nil {
		return PreflightResponse{}, err
	}
	defer closePGX(srcConn)

	dstCfg, dstSec, dstRelease, err := conns.OpenConfig(ctx, req.TargetConnID)
	if err != nil {
		return PreflightResponse{}, err
	}
	if dstRelease != nil {
		defer dstRelease()
	}
	dstPGXCfg, err := logical.BuildPGXConfig(dstCfg, dstSec)
	if err != nil {
		return PreflightResponse{}, err
	}
	dstConn, err := pgx.ConnectConfig(ctx, dstPGXCfg)
	if err != nil {
		return PreflightResponse{}, fmt.Errorf("syncpg: connect target: %w", err)
	}
	defer closePGX(dstConn)

	resolved, err := ResolveMappings(ctx, srcConn, dstConn, pairs)
	if err != nil {
		if pf, ok := AsPreflightFailure(err); ok {
			resp.Checks = append(resp.Checks, changesource.Check{
				Name:    "mapping",
				Failed:  true,
				Message: pf.Message,
				Fix:     pf.Hint,
			})
			resp.Failure = pf
			return resp, nil
		}
		return PreflightResponse{}, err
	}
	resp.Checks = append(resp.Checks, changesource.Check{
		Name:    "mapping",
		Message: fmt.Sprintf("%d table mapping(s) validated", len(resolved)),
	})

	if _, err := OrderByForeignKeys(ctx, dstConn, resolved); err != nil {
		if pf, ok := AsPreflightFailure(err); ok {
			resp.Checks = append(resp.Checks, changesource.Check{
				Name:    "foreign_keys",
				Failed:  true,
				Message: pf.Message,
				Fix:     pf.Hint,
			})
			resp.Failure = pf
			return resp, nil
		}
		return PreflightResponse{}, err
	}
	resp.Checks = append(resp.Checks, changesource.Check{
		Name:    "foreign_keys",
		Message: "target foreign-key ordering validated",
	})

	resp.Checks = append(resp.Checks, checkTargetSideEffects(ctx, dstConn, resolved)...)
	for _, c := range resp.Checks {
		if c.Failed && resp.Failure == nil {
			resp.Failure = &PreflightFailure{
				Kind:    ErrKindPreflightFailed,
				Message: c.Message,
				Hint:    c.Fix,
			}
			break
		}
	}
	return resp, nil
}

// DropSlot drops the logical replication slot and publication for handle on sourceConnID.
func DropSlot(ctx context.Context, conns *connections.Service, sourceConnID, handle string, log *slog.Logger) error {
	src, err := logical.Open(ctx, conns, sourceConnID, nil, log)
	if err != nil {
		return err
	}
	defer func() {
		cctx, cancel := context.WithTimeout(context.Background(), cleanupTimeout)
		defer cancel()
		_ = src.Close(cctx)
	}()
	return src.Drop(ctx, changesource.Spec{Handle: handle})
}

func normalizePairs(tables []changesource.Table, mapping []TablePair) []TablePair {
	if len(mapping) > 0 {
		out := make([]TablePair, len(mapping))
		for i, p := range mapping {
			p.Source = normTable(p.Source)
			if p.Target.Name == "" {
				p.Target = p.Source
			} else {
				p.Target = normTable(p.Target)
			}
			out[i] = p
		}
		return out
	}
	out := make([]TablePair, len(tables))
	for i, t := range tables {
		nt := normTable(t)
		out[i] = TablePair{Source: nt, Target: nt}
	}
	return out
}

func checkTargetSideEffects(ctx context.Context, dstConn *pgx.Conn, tables []*ResolvedTable) []changesource.Check {
	var checks []changesource.Check
	for _, rt := range tables {
		t := normTable(rt.Target)
		qName := sqldialect.Postgres.QualifyTable(t.Schema, t.Name)

		var setNullCount int
		if err := dstConn.QueryRow(ctx, `
			SELECT count(*)
			FROM pg_constraint c
			JOIN pg_class cl ON cl.oid = c.conrelid
			JOIN pg_namespace n ON n.oid = cl.relnamespace
			WHERE n.nspname = $1 AND cl.relname = $2
			  AND c.contype = 'f' AND (c.confdeltype = 'n' OR c.confupdtype = 'n')`,
			t.Schema, t.Name,
		).Scan(&setNullCount); err == nil && setNullCount > 0 {
			checks = append(checks, changesource.Check{
				Name:    "target_set_null:" + t.Schema + "." + t.Name,
				Warning: true,
				Message: fmt.Sprintf("target table %s has %d foreign key(s) with ON DELETE/UPDATE SET NULL; target-side cascading nulls are not visible in the source stream", qName, setNullCount),
				Fix:     "Prefer ON DELETE NO ACTION or RESTRICT on the target, or run a periodic compare job.",
			})
		}

		var trigCount int
		if err := dstConn.QueryRow(ctx, `
			SELECT count(*)
			FROM pg_trigger tg
			JOIN pg_class cl ON cl.oid = tg.tgrelid
			JOIN pg_namespace n ON n.oid = cl.relnamespace
			WHERE n.nspname = $1 AND cl.relname = $2 AND NOT tg.tgisinternal`,
			t.Schema, t.Name,
		).Scan(&trigCount); err == nil && trigCount > 0 {
			checks = append(checks, changesource.Check{
				Name:    "target_triggers:" + t.Schema + "." + t.Name,
				Warning: true,
				Message: fmt.Sprintf("target table %s has %d user trigger(s) that may mutate synced rows", qName, trigCount),
				Fix:     "Disable non-essential triggers on the target or verify their side effects.",
			})
		}
	}
	return checks
}

func closePGX(c *pgx.Conn) {
	if c == nil {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), cleanupTimeout)
	defer cancel()
	_ = c.Close(ctx)
}
