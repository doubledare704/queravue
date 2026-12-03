package tasks

import (
	"fmt"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
	"github.com/doubledare704/queravue/core/internal/tasks/schedule"
)

// BuiltTrigger pairs a stored trigger with its evaluator.
type BuiltTrigger struct {
	Def      *queravuev1.Trigger
	Schedule schedule.Trigger
}

// BuildTriggers validates stored triggers and builds their evaluators.
func BuildTriggers(defs []*queravuev1.Trigger) ([]BuiltTrigger, error) {
	if len(defs) > MaxTriggers {
		return nil, fmt.Errorf("a job has at most %d triggers", MaxTriggers)
	}
	built := make([]BuiltTrigger, 0, len(defs))
	seen := map[string]bool{}
	for i, def := range defs {
		if def.GetId() == "" || seen[def.GetId()] {
			return nil, fmt.Errorf("trigger %d needs a unique id", i+1)
		}
		seen[def.GetId()] = true
		trigger, err := buildTrigger(def)
		if err != nil {
			return nil, fmt.Errorf("trigger %d: %w", i+1, err)
		}
		built = append(built, BuiltTrigger{Def: def, Schedule: trigger})
	}
	return built, nil
}

func buildTrigger(def *queravuev1.Trigger) (schedule.Trigger, error) {
	switch s := def.GetSchedule().(type) {
	case *queravuev1.Trigger_Cron:
		loc, err := schedule.LoadZone(s.Cron.GetTimeZone())
		if err != nil {
			return schedule.Trigger{}, err
		}
		return schedule.NewCron(def.GetId(), s.Cron.GetExpression(), loc)
	case *queravuev1.Trigger_Interval:
		every := durationSeconds(s.Interval.GetEverySeconds())
		anchor := s.Interval.GetAnchor()
		if anchor == nil {
			return schedule.Trigger{}, fmt.Errorf("an interval trigger needs an anchor time")
		}
		return schedule.NewInterval(def.GetId(), every, anchor.AsTime(), nil)
	case *queravuev1.Trigger_Once:
		if s.Once.GetAt() == nil {
			return schedule.Trigger{}, fmt.Errorf("a once trigger needs a time")
		}
		return schedule.NewOnce(def.GetId(), s.Once.GetAt().AsTime(), nil), nil
	}
	return schedule.Trigger{}, fmt.Errorf("a trigger needs a cron, interval or once schedule")
}

// RunTriggerKindOf names the fire source for a trigger evaluator.
func RunTriggerKindOf(t schedule.Trigger) queravuev1.RunTriggerKind {
	switch t.Kind() {
	case schedule.KindCron:
		return queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_CRON
	case schedule.KindInterval:
		return queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_INTERVAL
	case schedule.KindOnce:
		return queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_ONCE
	}
	return queravuev1.RunTriggerKind_RUN_TRIGGER_KIND_UNSPECIFIED
}
