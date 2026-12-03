package tasks

import (
	"fmt"
	"sync"
)

type registry struct {
	mu      sync.RWMutex
	runners map[Kind]Runner
	order   []Kind
}

// NewRegistry returns an empty Registry.
func NewRegistry() Registry { return &registry{runners: map[Kind]Runner{}} }

func (r *registry) Register(runner Runner) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	kind := runner.Kind()
	if _, taken := r.runners[kind]; taken {
		return fmt.Errorf("tasks: a runner for kind %q is already registered", kind)
	}
	r.runners[kind] = runner
	r.order = append(r.order, kind)
	return nil
}

func (r *registry) Runner(kind Kind) (Runner, bool) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	runner, ok := r.runners[kind]
	return runner, ok
}

func (r *registry) Kinds() []Kind {
	r.mu.RLock()
	defer r.mu.RUnlock()
	return append([]Kind(nil), r.order...)
}
