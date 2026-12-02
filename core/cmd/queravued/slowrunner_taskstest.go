//go:build taskstest

package main

import (
	"context"
	"time"

	"github.com/doubledare704/queravue/core/internal/tasks"
)

// slowRunner lets the crash test kill the agent in the middle of a run.
type slowRunner struct{}

func (slowRunner) Kind() tasks.Kind                          { return tasks.KindScript }
func (slowRunner) Validate(context.Context, tasks.Job) error { return nil }

func (slowRunner) Run(ctx context.Context, _ tasks.Job, env *tasks.RunEnv) (tasks.RunResult, error) {
	env.Log.Log(tasks.LevelInfo, "slow run started")
	select {
	case <-ctx.Done():
		return tasks.RunResult{}, ctx.Err()
	case <-time.After(time.Minute):
		return tasks.RunResult{}, nil
	}
}

func init() { builtinRunners = append(builtinRunners, slowRunner{}) }
