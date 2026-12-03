package api

import (
	"context"
	"path/filepath"
	"testing"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestOutputRootsRPCs(t *testing.T) {
	f := newTaskFixture(t)
	ctx := context.Background()
	got, err := f.svc.GetOutputRoots(ctx, &queravuev1.GetOutputRootsRequest{})
	if err != nil || len(got.GetRoots()) != 1 || got.GetRoots()[0].GetId() != "default" {
		t.Fatalf("default roots = %v, %v", got.GetRoots(), err)
	}
	dir := filepath.Join(t.TempDir(), "out")
	set, err := f.svc.SetOutputRoots(ctx, &queravuev1.SetOutputRootsRequest{Roots: []*queravuev1.OutputRoot{{Path: dir}}})
	if err != nil || set.GetError() != nil || len(set.GetRoots()) != 1 || set.GetRoots()[0].GetId() == "" {
		t.Fatalf("SetOutputRoots = %v, %v", set, err)
	}
	bad, err := f.svc.SetOutputRoots(ctx, &queravuev1.SetOutputRootsRequest{Roots: []*queravuev1.OutputRoot{{Path: "relative"}}})
	if err != nil || bad.GetError().GetKind() != queravuev1.TaskErrorKind_TASK_ERROR_KIND_PATH_ESCAPES_ROOT {
		t.Fatalf("relative path = %v, %v", bad, err)
	}
}
