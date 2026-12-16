package server

import (
	"context"
	"log/slog"
	"path/filepath"
	"testing"

	"google.golang.org/grpc"

	"github.com/doubledare704/queravue/core/internal/crashreport"
)

func TestHandlerPanicWritesCrashReport(t *testing.T) {
	dir := t.TempDir()
	crashreport.Install(dir)
	intercept := recoverUnary(slog.Default())
	_, err := intercept(context.Background(), nil, &grpc.UnaryServerInfo{FullMethod: "/queravue.v1.Query/Run"},
		func(context.Context, any) (any, error) { panic("boom") })
	if err == nil {
		t.Fatal("want error")
	}
	files, _ := filepath.Glob(filepath.Join(dir, crashreport.FilePrefix+"*"))
	if len(files) != 1 {
		t.Fatalf("want one report, got %v", files)
	}
}
