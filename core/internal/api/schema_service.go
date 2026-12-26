package api

import (
	"context"
	"strings"

	"google.golang.org/grpc/codes"
	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/engine"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/results"
	"github.com/doubledare704/queravue/core/internal/schema"
	"github.com/doubledare704/queravue/core/internal/session"
)

// SchemaService implements queravuev1.SchemaServiceServer.
type SchemaService struct {
	queravuev1.UnimplementedSchemaServiceServer

	sessions *session.Manager
	cache    *schema.Cache
}

// NewSchemaService returns a SchemaService handler.
func NewSchemaService(s *session.Manager, c *schema.Cache) *SchemaService {
	if c == nil {
		c = schema.NewCache()
	}
	return &SchemaService{sessions: s, cache: c}
}

func (s *SchemaService) getInspector(sessionID string) (*session.Session, engine.SchemaInspector, error) {
	return getCapability[engine.SchemaInspector](s.sessions, sessionID, true, "connection does not support schema inspection")
}

// A driver connection serves one request at a time; a second one can break it.
func inSlot[T any](ctx context.Context, sess *session.Session, op string, f func(context.Context) (T, error)) (out T, err error) {
	err = sess.RunWhenFree(ctx, func(ctx context.Context) (err error) {
		out, err = f(ctx)
		return err
	})
	if err != nil {
		return out, status.Errorf(codes.Internal, "%s: %v", op, err)
	}
	return out, nil
}

// ListDatabases implements the RPC.
func (s *SchemaService) ListDatabases(ctx context.Context, req *queravuev1.ListDatabasesRequest) (*queravuev1.ListDatabasesResponse, error) {
	sess, inspector, err := s.getInspector(req.GetSessionId())
	if err != nil {
		return nil, err
	}

	if !req.GetRefresh() {
		if cached, ok := s.cache.GetDatabases(sess.ID); ok {
			return &queravuev1.ListDatabasesResponse{Databases: cached}, nil
		}
	}

	dbs, err := inSlot(ctx, sess, "list databases", inspector.ListDatabases)
	if err != nil {
		return nil, err
	}

	s.cache.SetDatabases(sess.ID, dbs)
	return &queravuev1.ListDatabasesResponse{Databases: dbs}, nil
}

// ListSchemas implements the RPC.
func (s *SchemaService) ListSchemas(ctx context.Context, req *queravuev1.ListSchemasRequest) (*queravuev1.ListSchemasResponse, error) {
	sess, inspector, err := s.getInspector(req.GetSessionId())
	if err != nil {
		return nil, err
	}

	if !req.GetRefresh() {
		if cached, ok := s.cache.GetSchemas(sess.ID, req.GetDatabase()); ok {
			return &queravuev1.ListSchemasResponse{Schemas: cached}, nil
		}
	}

	schemas, err := inSlot(ctx, sess, "list schemas", func(ctx context.Context) ([]string, error) {
		return inspector.ListSchemas(ctx, req.GetDatabase())
	})
	if err != nil {
		return nil, err
	}

	s.cache.SetSchemas(sess.ID, req.GetDatabase(), schemas)
	return &queravuev1.ListSchemasResponse{Schemas: schemas}, nil
}

// ListObjects implements the RPC.
func (s *SchemaService) ListObjects(ctx context.Context, req *queravuev1.ListObjectsRequest) (*queravuev1.ListObjectsResponse, error) {
	sess, inspector, err := s.getInspector(req.GetSessionId())
	if err != nil {
		return nil, err
	}

	if !req.GetRefresh() {
		if cached, ok := s.cache.GetObjects(sess.ID, req.GetDatabase(), req.GetSchema()); ok {
			return &queravuev1.ListObjectsResponse{Objects: toProtoObjects(filterSystem(cached, req.GetIncludeSystem()))}, nil
		}
	}

	objs, err := inSlot(ctx, sess, "list objects", func(ctx context.Context) ([]engine.SchemaObject, error) {
		return inspector.ListObjects(ctx, req.GetDatabase(), req.GetSchema())
	})
	if err != nil {
		return nil, err
	}

	s.cache.SetObjects(sess.ID, req.GetDatabase(), req.GetSchema(), objs)
	return &queravuev1.ListObjectsResponse{Objects: toProtoObjects(filterSystem(objs, req.GetIncludeSystem()))}, nil
}

// filterSystem hides MongoDB system.* collections unless asked. The cache
// holds the full list so the flag never affects the cache key.
func filterSystem(objs []engine.SchemaObject, include bool) []engine.SchemaObject {
	if include {
		return objs
	}
	out := make([]engine.SchemaObject, 0, len(objs))
	for _, o := range objs {
		if (o.Type == engine.ObjectTypeCollection || o.Type == engine.ObjectTypeTimeSeries) && strings.HasPrefix(o.Name, "system.") {
			continue
		}
		out = append(out, o)
	}
	return out
}

// GetTableDetails implements the RPC.
func (s *SchemaService) GetTableDetails(ctx context.Context, req *queravuev1.GetTableDetailsRequest) (*queravuev1.GetTableDetailsResponse, error) {
	sess, inspector, err := s.getInspector(req.GetSessionId())
	if err != nil {
		return nil, err
	}

	ref := req.GetTableRef()
	if ref == nil || ref.GetTable() == "" {
		return nil, status.Error(codes.InvalidArgument, "table reference is required")
	}

	if !req.GetRefresh() {
		if cached, ok := s.cache.GetTableDetails(sess.ID, ref.GetDatabase(), ref.GetSchema(), ref.GetTable()); ok {
			return toProtoTableDetails(cached, ref), nil
		}
	}

	td, err := inSlot(ctx, sess, "describe table", func(ctx context.Context) (engine.TableDetails, error) {
		return inspector.DescribeTable(ctx, ref.GetDatabase(), ref.GetSchema(), ref.GetTable())
	})
	if err != nil {
		return nil, err
	}

	s.cache.SetTableDetails(sess.ID, ref.GetDatabase(), ref.GetSchema(), ref.GetTable(), td)
	return toProtoTableDetails(td, ref), nil
}

// RefreshSchema implements the RPC.
func (s *SchemaService) RefreshSchema(_ context.Context, req *queravuev1.RefreshSchemaRequest) (*queravuev1.RefreshSchemaResponse, error) {
	s.cache.Invalidate(req.GetSessionId(), req.GetTableRef())
	return &queravuev1.RefreshSchemaResponse{}, nil
}

func toProtoObjects(objs []engine.SchemaObject) []*queravuev1.SchemaObject {
	out := make([]*queravuev1.SchemaObject, len(objs))
	for i, o := range objs {
		t := queravuev1.SchemaObjectType_SCHEMA_OBJECT_TYPE_TABLE
		switch o.Type {
		case engine.ObjectTypeView:
			t = queravuev1.SchemaObjectType_SCHEMA_OBJECT_TYPE_VIEW
		case engine.ObjectTypeMaterializedView:
			t = queravuev1.SchemaObjectType_SCHEMA_OBJECT_TYPE_MATERIALIZED_VIEW
		case engine.ObjectTypeCollection:
			t = queravuev1.SchemaObjectType_SCHEMA_OBJECT_TYPE_COLLECTION
		case engine.ObjectTypeTimeSeries:
			t = queravuev1.SchemaObjectType_SCHEMA_OBJECT_TYPE_TIME_SERIES
		}
		out[i] = &queravuev1.SchemaObject{
			Name:             o.Name,
			Type:             t,
			RowCountEstimate: o.EstimatedRows,
			Capped:           o.Capped,
			SizeBytes:        o.SizeBytes,
		}
	}
	return out
}

func toProtoTableDetails(td engine.TableDetails, ref *queravuev1.TableRef) *queravuev1.GetTableDetailsResponse {
	t := queravuev1.SchemaObjectType_SCHEMA_OBJECT_TYPE_TABLE
	switch td.Type {
	case engine.ObjectTypeView:
		t = queravuev1.SchemaObjectType_SCHEMA_OBJECT_TYPE_VIEW
	case engine.ObjectTypeMaterializedView:
		t = queravuev1.SchemaObjectType_SCHEMA_OBJECT_TYPE_MATERIALIZED_VIEW
	case engine.ObjectTypeCollection:
		t = queravuev1.SchemaObjectType_SCHEMA_OBJECT_TYPE_COLLECTION
	case engine.ObjectTypeTimeSeries:
		t = queravuev1.SchemaObjectType_SCHEMA_OBJECT_TYPE_TIME_SERIES
	}

	cols := make([]*queravuev1.ColumnDetails, len(td.Columns))
	for i, c := range td.Columns {
		cols[i] = &queravuev1.ColumnDetails{
			Name:            c.Name,
			TypeName:        c.TypeName,
			Kind:            results.KindToProto(c.Kind),
			Nullable:        c.Nullable,
			DefaultValue:    c.DefaultValue,
			IsPrimaryKey:    c.IsPrimaryKey,
			PrimaryKeyOrder: uint32(c.PrimaryKeyOrder), //nolint:gosec // order is non-negative
			Identity:        c.Identity,
			Collation:       c.Collation,
		}
	}

	indexes := make([]*queravuev1.IndexDetails, len(td.Indexes))
	for i, idx := range td.Indexes {
		indexes[i] = &queravuev1.IndexDetails{
			Name:      idx.Name,
			Columns:   idx.Columns,
			IsUnique:  idx.IsUnique,
			IsPrimary: idx.IsPrimary,
		}
	}

	fks := make([]*queravuev1.ForeignKeyDetails, len(td.ForeignKeys))
	for i, fk := range td.ForeignKeys {
		fks[i] = &queravuev1.ForeignKeyDetails{
			Name:              fk.Name,
			Columns:           fk.Columns,
			ReferencedSchema:  fk.ReferencedSchema,
			ReferencedTable:   fk.ReferencedTable,
			ReferencedColumns: fk.ReferencedColumns,
			OnDelete:          referentialActionToProto(fk.OnDelete),
			OnUpdate:          referentialActionToProto(fk.OnUpdate),
		}
	}

	return &queravuev1.GetTableDetailsResponse{
		TableRef:           ref,
		Type:               t,
		Columns:            cols,
		Indexes:            indexes,
		ForeignKeys:        fks,
		RowCountEstimate:   td.EstimatedRows,
		CanEdit:            td.CanEdit,
		EditDisabledReason: td.EditDisabledReason,
	}
}

func referentialActionToProto(a engine.ReferentialAction) queravuev1.ReferentialAction {
	switch a {
	case engine.ReferentialNoAction:
		return queravuev1.ReferentialAction_REFERENTIAL_ACTION_NO_ACTION
	case engine.ReferentialRestrict:
		return queravuev1.ReferentialAction_REFERENTIAL_ACTION_RESTRICT
	case engine.ReferentialCascade:
		return queravuev1.ReferentialAction_REFERENTIAL_ACTION_CASCADE
	case engine.ReferentialSetNull:
		return queravuev1.ReferentialAction_REFERENTIAL_ACTION_SET_NULL
	case engine.ReferentialSetDefault:
		return queravuev1.ReferentialAction_REFERENTIAL_ACTION_SET_DEFAULT
	case engine.ReferentialDefault:
		return queravuev1.ReferentialAction_REFERENTIAL_ACTION_UNSPECIFIED
	}
	return queravuev1.ReferentialAction_REFERENTIAL_ACTION_UNSPECIFIED
}

func referentialActionFromProto(a queravuev1.ReferentialAction) engine.ReferentialAction {
	switch a {
	case queravuev1.ReferentialAction_REFERENTIAL_ACTION_NO_ACTION:
		return engine.ReferentialNoAction
	case queravuev1.ReferentialAction_REFERENTIAL_ACTION_RESTRICT:
		return engine.ReferentialRestrict
	case queravuev1.ReferentialAction_REFERENTIAL_ACTION_CASCADE:
		return engine.ReferentialCascade
	case queravuev1.ReferentialAction_REFERENTIAL_ACTION_SET_NULL:
		return engine.ReferentialSetNull
	case queravuev1.ReferentialAction_REFERENTIAL_ACTION_SET_DEFAULT:
		return engine.ReferentialSetDefault
	case queravuev1.ReferentialAction_REFERENTIAL_ACTION_UNSPECIFIED:
		return engine.ReferentialDefault
	}
	return engine.ReferentialDefault
}
