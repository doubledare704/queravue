package api_test

import (
	"context"
	"path/filepath"
	"testing"
	"time"

	"google.golang.org/grpc/status"

	"github.com/doubledare704/queravue/core/internal/api"
	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/session"
)

func TestSchemaService_WaitsForTheStatementSlot(t *testing.T) {
	mgr := session.NewManager(sqliteOpener{dbPath: filepath.Join(t.TempDir(), "slot.db")})
	t.Cleanup(mgr.Shutdown)
	sess, err := mgr.Open(context.Background(), "slot-conn")
	if err != nil {
		t.Fatalf("open session: %v", err)
	}
	svc := api.NewSchemaService(mgr, nil)

	calls := map[string]func(context.Context) error{
		"ListDatabases": func(ctx context.Context) error {
			_, err := svc.ListDatabases(ctx, &queravuev1.ListDatabasesRequest{SessionId: sess.ID, Refresh: true})
			return err
		},
		"ListSchemas": func(ctx context.Context) error {
			_, err := svc.ListSchemas(ctx, &queravuev1.ListSchemasRequest{SessionId: sess.ID, Refresh: true})
			return err
		},
		"ListObjects": func(ctx context.Context) error {
			_, err := svc.ListObjects(ctx, &queravuev1.ListObjectsRequest{SessionId: sess.ID, Schema: "main", Refresh: true})
			return err
		},
		"GetTableDetails": func(ctx context.Context) error {
			_, err := svc.GetTableDetails(ctx, &queravuev1.GetTableDetailsRequest{SessionId: sess.ID, TableRef: &queravuev1.TableRef{Table: "sqlite_schema"}, Refresh: true})
			return err
		},
	}
	for name, call := range calls {
		t.Run(name, func(t *testing.T) {
			_, finish, err := sess.Begin(context.Background())
			if err != nil {
				t.Fatalf("begin: %v", err)
			}
			done := make(chan error, 1)
			go func() { done <- call(context.Background()) }()
			select {
			case err := <-done:
				t.Errorf("ran while the slot was held (code %v)", status.Code(err))
				finish()
				return
			case <-time.After(150 * time.Millisecond):
			}
			finish()
			if err := <-done; err != nil {
				t.Errorf("after release: %v", err)
			}
		})
	}
}
