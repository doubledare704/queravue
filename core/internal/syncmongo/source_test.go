package syncmongo

import (
	"errors"
	"strings"
	"testing"

	"go.mongodb.org/mongo-driver/v2/mongo"

	"github.com/doubledare704/queravue/core/internal/changesource"
)

func TestResumeFailuresRequireRecopy(t *testing.T) {
	for _, code := range []int32{286, 280, 260} {
		err := safeError(mongo.CommandError{Code: code, Message: "canary-row canary-secret"})
		if !errors.Is(err, changesource.ErrRecopyRequired) || strings.Contains(err.Error(), "canary") {
			t.Fatalf("unexpected resume classification for %d: %v", code, err)
		}
	}
}
func TestCollectionLifecycleStopsSync(t *testing.T) {
	for _, op := range []string{"drop", "rename", "dropDatabase", "invalidate"} {
		event := streamEvent{Op: op}
		if _, _, err := event.change(); !errors.Is(err, changesource.ErrSchemaDrift) {
			t.Errorf("%s: %v", op, err)
		}
	}
}

func TestReconcileVersionCheck(t *testing.T) {
	for _, tc := range []struct {
		version []int
		failed  bool
	}{{nil, true}, {[]int{5, 0, 29}, true}, {[]int{6, 0, 0}, false}, {[]int{8, 0, 34}, false}} {
		if check := reconcileVersionCheck(tc.version); check.Failed != tc.failed {
			t.Fatalf("version %v returned %+v", tc.version, check)
		}
	}
}
