package schemadiff

import (
	"context"
	"encoding/json"
	"fmt"
	"maps"
	"sort"
	"strings"

	"github.com/doubledare704/queravue/core/internal/engine"
)

// ReadMongo builds a normalised MongoDB snapshot from CollectionManager, IndexManager, and optional ValidationManager.
func ReadMongo(ctx context.Context, cm engine.CollectionManager, im engine.IndexManager, vm engine.ValidationManager, database string) (*Snapshot, error) {
	specs, err := cm.ListCollections(ctx, database)
	if err != nil {
		return nil, fmt.Errorf("schemadiff: mongo: list collections: %w", err)
	}
	snap := &Snapshot{Family: Mongo, Database: database, Unsupported: map[string]uint64{}}
	for _, spec := range specs {
		if strings.HasPrefix(spec.Name, "system.") {
			continue
		}
		switch spec.Type {
		case engine.ObjectTypeView:
			snap.Views = append(snap.Views, spec.Name)
			continue
		case engine.ObjectTypeTimeSeries:
			snap.Unsupported["time_series"]++
			continue
		}
		infos, err := im.ListIndexes(ctx, database, "", spec.Name)
		if err != nil {
			return nil, fmt.Errorf("schemadiff: mongo: list indexes for %s: %w", spec.Name, err)
		}
		var indexes []engine.IndexSpec
		for _, info := range infos {
			if info.IsPrimary || info.Spec.Name == "_id_" {
				continue
			}
			indexes = append(indexes, info.Spec)
		}
		var rule engine.ValidationRule
		if vm != nil {
			r, err := vm.GetValidation(ctx, database, spec.Name)
			if err != nil {
				if engine.KindOf(err) == engine.KindUnsupported {
					snap.Unsupported["validators"]++
				} else {
					return nil, fmt.Errorf("schemadiff: mongo: get validation for %s: %w", spec.Name, err)
				}
			} else {
				rule = r
			}
		}
		snap.Collections = append(snap.Collections, Collection{
			Name: spec.Name, Capped: spec.Capped, Indexes: indexes, Validation: rule,
		})
	}
	Normalize(snap)
	return snap, nil
}

func normalizeMongo(s *Snapshot) {
	sort.Slice(s.Collections, func(i, j int) bool { return s.Collections[i].Name < s.Collections[j].Name })
	sort.Strings(s.Views)
	for i := range s.Collections {
		c := &s.Collections[i]
		for j := range c.Indexes {
			c.Indexes[j] = normalizeMongoIndex(c.Indexes[j])
		}
		sort.Slice(c.Indexes, func(a, b int) bool { return c.Indexes[a].Name < c.Indexes[b].Name })
		c.Validation = normalizeValidationRule(c.Validation)
	}
}

func normalizeMongoIndex(ix engine.IndexSpec) engine.IndexSpec {
	out := ix
	out.Keys = append([]engine.IndexKey(nil), ix.Keys...)
	out.PartialPredicate = canonicalJSON(ix.PartialPredicate)
	if len(ix.Options) > 0 {
		opts := make(map[string]string, len(ix.Options))
		for k, v := range ix.Options {
			norm := canonicalJSON(v)
			if (k == "sparse" || k == "hidden") && norm == "false" {
				continue
			}
			opts[k] = norm
		}
		if len(opts) > 0 {
			out.Options = opts
		} else {
			out.Options = nil
		}
	}
	return out
}

func normalizeValidationRule(r engine.ValidationRule) engine.ValidationRule {
	v := canonicalJSON(r.Validator)
	if v == "" || v == "{}" {
		return engine.ValidationRule{}
	}
	level := strings.ToLower(strings.TrimSpace(r.Level))
	if level == "" {
		level = "strict"
	}
	action := strings.ToLower(strings.TrimSpace(r.Action))
	if action == "" {
		action = "error"
	}
	return engine.ValidationRule{Validator: v, Level: level, Action: action}
}

func canonicalJSON(text string) string {
	trimmed := strings.TrimSpace(text)
	if trimmed == "" {
		return ""
	}
	dec := json.NewDecoder(strings.NewReader(trimmed))
	dec.UseNumber()
	var val any
	if err := dec.Decode(&val); err != nil {
		return trimmed
	}
	b, err := json.Marshal(val)
	if err != nil {
		return trimmed
	}
	return string(b)
}

func cloneOptions(opts map[string]string) map[string]string {
	if len(opts) == 0 {
		return nil
	}
	return maps.Clone(opts)
}
