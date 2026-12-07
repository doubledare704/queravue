// Package schemamigrate turns selected schema changes into an ordered, reviewed migration (ADR 0034 §3, §7).
package schemamigrate

import (
	"fmt"
	"strings"

	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Error is a failure the user can act on; it maps to a CompareError.
type Error struct {
	Kind    pb.CompareErrorKind
	Message string
	Hint    string
}

func (e *Error) Error() string { return e.Message }

func invalid(format string, args ...any) *Error {
	return &Error{Kind: pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, Message: fmt.Sprintf(format, args...)}
}

// Selection is the closure of the chosen changes, in the order of the diff.
type Selection struct {
	Changes  []*pb.SchemaChangeItem
	Added    []string
	Warnings []string
}

// Close adds the changes the selected ones depend on. items must be in diff order, which is run order.
func Close(items []*pb.SchemaChangeItem, selected []string) (*Selection, error) {
	byID := make(map[string]*pb.SchemaChangeItem, len(items))
	for _, it := range items {
		if byID[it.Id] != nil {
			return nil, invalid("change id %q is not unique", it.Id)
		}
		byID[it.Id] = it
	}
	if len(selected) == 0 {
		return nil, invalid("no changes selected")
	}
	chosen := map[string]bool{}
	requiredBy := map[string]string{}
	var queue []string
	for _, id := range selected {
		if byID[id] == nil {
			return nil, invalid("unknown change %q", id)
		}
		if !chosen[id] {
			chosen[id] = true
			queue = append(queue, id)
		}
	}
	selectedSet := map[string]bool{}
	for id := range chosen {
		selectedSet[id] = true
	}
	for len(queue) > 0 {
		id := queue[0]
		queue = queue[1:]
		for _, dep := range byID[id].DependsOn {
			if byID[dep] == nil || chosen[dep] {
				continue
			}
			chosen[dep] = true
			requiredBy[dep] = id
			queue = append(queue, dep)
		}
	}
	sel := &Selection{}
	var unsupported []string
	for _, it := range items {
		if !chosen[it.Id] {
			continue
		}
		if it.Risk == pb.ChangeRisk_CHANGE_RISK_UNSUPPORTED {
			unsupported = append(unsupported, it.Id+": "+it.Reason)
			continue
		}
		sel.Changes = append(sel.Changes, it)
		if !selectedSet[it.Id] {
			sel.Added = append(sel.Added, it.Id)
			sel.Warnings = append(sel.Warnings, fmt.Sprintf("added %s because %s needs it", it.Id, requiredBy[it.Id]))
		}
	}
	if len(unsupported) > 0 {
		return nil, &Error{
			Kind:    pb.CompareErrorKind_COMPARE_ERROR_KIND_UNSUPPORTED,
			Message: "cannot migrate: " + strings.Join(unsupported, "; "),
			Hint:    "deselect these changes or make them by hand",
		}
	}
	return sel, nil
}
