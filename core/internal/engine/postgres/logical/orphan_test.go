package logical

import "testing"

func TestIsOrphanName(t *testing.T) {
	for name, want := range map[string]bool{
		"queravue_job1":       true,
		"queravue_old_sync_2": true,
		"queravue_":           false,
		"other_slot":          false,
		"Queravue_job1":       false,
		"queravue_job-1":      false,
		"queravue_a;drop":     false,
		"":                    false,
	} {
		if got := IsOrphanName(name); got != want {
			t.Errorf("IsOrphanName(%q) = %v, want %v", name, got, want)
		}
	}
}
