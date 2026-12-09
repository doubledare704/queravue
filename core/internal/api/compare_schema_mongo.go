package api

import (
	"context"
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/schemadiff"
	"github.com/doubledare704/queravue/core/internal/schemamigrate"
	"github.com/doubledare704/queravue/core/internal/session"
)

func isMongoSchemaSession(sess *session.Session) bool {
	fam, ok := schemadiff.FamilyOf(sess.Desc.Family)
	return ok && fam == schemadiff.Mongo
}

func (s *CompareService) readMongoSnapshot(ctx context.Context, sess *session.Session, side *pb.CompareSide, opts *pb.SchemaDiffOptions) (*schemadiff.Snapshot, *pb.CompareError) {
	cm, hasCM := engine.As[engine.CollectionManager](sess.Conn)
	im, hasIM := engine.As[engine.IndexManager](sess.Conn)
	if !hasCM || !hasIM {
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED, sess.Desc.DisplayName+" cannot be schema-compared yet", "")
	}
	vm, _ := engine.As[engine.ValidationManager](sess.Conn)
	rctx, finish, err := beginSession(ctx, sess)
	if err != nil {
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, err.Error(), "")
	}
	defer finish()
	snap, err := schemadiff.ReadMongo(rctx, cm, im, vm, side.GetDatabase())
	if err != nil {
		s.log.Warn("schema diff: read mongo catalog", "engine", sess.Desc.ID, "kind", engine.KindOf(err))
		if engine.KindOf(err) == engine.KindInvalidConfig {
			return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "database is required to compare MongoDB schemas", "select a database or set a default database on the connection")
		}
		return nil, compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, "cannot read the schema", "check the connection and permissions")
	}
	narrow(snap, opts)
	return snap, nil
}

func mongoTargetFor(sess *session.Session, database string) schemamigrate.MongoTarget {
	cm, _ := engine.As[engine.CollectionManager](sess.Conn)
	iw, _ := engine.As[engine.IndexWriter](sess.Conn)
	vm, _ := engine.As[engine.ValidationManager](sess.Conn)
	return schemamigrate.MongoTarget{Collections: cm, Indexes: iw, Validation: vm, Database: database}
}

func (s *CompareService) buildMongoMigration(ctx context.Context, d *schemaDiff, sess *session.Session, selected []string) *pb.BuildMigrationResponse {
	sel, err := schemamigrate.Close(d.result.Changes, selected)
	if err != nil {
		return &pb.BuildMigrationResponse{Error: migrationError(err)}
	}
	mig, err := schemamigrate.BuildMongo(ctx, mongoTargetFor(sess, d.targetSide.GetDatabase()), sel)
	if err != nil {
		return &pb.BuildMigrationResponse{Error: migrationError(err)}
	}
	return &pb.BuildMigrationResponse{
		Statements:     statementsToProto(mig.Script.Statements),
		Warnings:       append(sel.Warnings, mig.Script.Warnings...),
		AddedChangeIds: sel.Added,
		Transactional:  false,
	}
}

func (s *CompareService) applyMongoMigration(ctx context.Context, d *schemaDiff, sess *session.Session, req *pb.ApplyMigrationRequest) *pb.ApplyMigrationResponse {
	sel, err := schemamigrate.Close(d.result.Changes, req.GetSelectedChangeIds())
	if err != nil {
		return &pb.ApplyMigrationResponse{Error: migrationError(err)}
	}
	target := mongoTargetFor(sess, d.targetSide.GetDatabase())
	mig, err := schemamigrate.BuildMongo(ctx, target, sel)
	if err != nil {
		return &pb.ApplyMigrationResponse{Error: migrationError(err)}
	}
	total := uint64(len(mig.Steps))
	production := isProduction(ctx, s.connections, d.targetSide.GetConnectionId())
	if err := schemamigrate.Review(sel, mig.Script, production, req.GetConfirmed(), req.GetAcknowledgedChangeIds()); err != nil {
		return &pb.ApplyMigrationResponse{Total: total, Error: migrationError(err)}
	}
	rctx, finish, err := beginSession(ctx, sess)
	if err != nil {
		return &pb.ApplyMigrationResponse{Error: compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, err.Error(), "")}
	}
	defer finish()
	executed, runErr := schemamigrate.ApplyMongo(rctx, target, mig.Steps, func(stmt string, started time.Time, stepErr error) {
		recordHistory(s.history, sess.ConnectionID, stmt, started, 0, stepErr)
	})
	if executed > 0 {
		s.invalidateTarget(d.targetSide.GetConnectionId())
	}
	resp := &pb.ApplyMigrationResponse{Executed: uint64(executed), Total: total}
	if runErr != nil {
		resp.Error = partialRunError(runErr, executed, total, false)
	}
	return resp
}
