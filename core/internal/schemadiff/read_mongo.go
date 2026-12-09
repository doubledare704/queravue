package schemadiff

import (
	"context"
	"encoding/json"
	"fmt"
	"log/slog"
	"maps"
	"sort"
	"strings"
	"sync"

	"github.com/doubledare704/queravue/core/internal/engine"
)

const mongoMetadataWorkers = 8

// ReadMongo builds a normalised MongoDB snapshot from CollectionManager, IndexManager, and optional ValidationManager.
func ReadMongo(ctx context.Context, cm engine.CollectionManager, im engine.IndexManager, vm engine.ValidationManager, database string) (*Snapshot, error) {
	specs, err := cm.ListCollections(ctx, database)
	if err != nil {
		return nil, fmt.Errorf("schemadiff: mongo: list collections: %w", err)
	}
	snap := &Snapshot{Family: Mongo, Database: database, Unsupported: map[string]uint64{}}
	var todo []engine.CollectionSpec
	for _, spec := range specs {
		if strings.HasPrefix(spec.Name, "system.") {
			continue
		}
		switch spec.Type {
		case engine.ObjectTypeView:
			snap.Views = append(snap.Views, spec.Name)
		case engine.ObjectTypeTimeSeries:
			snap.TimeSeries = append(snap.TimeSeries, spec.Name)
			snap.Unsupported["time_series"]++
		default:
			todo = append(todo, spec)
		}
	}
	snap.Collections = make([]Collection, len(todo))
	unsupportedValidators, err := readMongoCollections(ctx, im, vm, database, todo, snap.Collections)
	if err != nil {
		return nil, err
	}
	if unsupportedValidators > 0 {
		snap.Unsupported["validators"] += unsupportedValidators
	}
	Normalize(snap)
	return snap, nil
}

func readMongoCollections(ctx context.Context, im engine.IndexManager, vm engine.ValidationManager, database string, specs []engine.CollectionSpec, out []Collection) (uint64, error) {
	if len(specs) == 0 {
		return 0, nil
	}
	rctx, cancel := context.WithCancel(ctx)
	defer cancel()
	sem := make(chan struct{}, mongoMetadataWorkers)
	var wg sync.WaitGroup
	var mu sync.Mutex
	var firstErr error
	var unsupportedVal uint64
	recordErr := func(err error) {
		mu.Lock()
		if firstErr == nil {
			firstErr = err
			cancel()
		}
		mu.Unlock()
	}

	for i, spec := range specs {
		if rctx.Err() != nil {
			break
		}
		wg.Add(1)
		sem <- struct{}{}
		go func(idx int, s engine.CollectionSpec) {
			defer wg.Done()
			defer func() { <-sem }()
			defer func() {
				if r := recover(); r != nil {
					slog.Error("schemadiff: mongo: metadata panic", "collection", s.Name, "panic", r)
					recordErr(fmt.Errorf("schemadiff: mongo: metadata panic for %s", s.Name))
				}
			}()
			if rctx.Err() != nil {
				return
			}
			coll, unsup, err := readOneMongoCollection(rctx, im, vm, database, s)
			if err != nil {
				recordErr(err)
				return
			}
			if unsup {
				mu.Lock()
				unsupportedVal++
				mu.Unlock()
			}
			out[idx] = coll
		}(i, spec)
	}
	wg.Wait()
	if firstErr != nil {
		return 0, firstErr
	}
	if err := ctx.Err(); err != nil {
		return 0, fmt.Errorf("schemadiff: mongo: read metadata: %w", err)
	}
	return unsupportedVal, nil
}

func readOneMongoCollection(ctx context.Context, im engine.IndexManager, vm engine.ValidationManager, database string, spec engine.CollectionSpec) (Collection, bool, error) {
	infos, err := im.ListIndexes(ctx, database, "", spec.Name)
	if err != nil {
		return Collection{}, false, fmt.Errorf("schemadiff: mongo: list indexes for %s: %w", spec.Name, err)
	}
	var indexes []engine.IndexSpec
	for _, info := range infos {
		if info.IsPrimary || info.Spec.Name == "_id_" {
			continue
		}
		indexes = append(indexes, info.Spec)
	}
	var rule engine.ValidationRule
	var unsupported bool
	if spec.Validation != nil {
		rule = *spec.Validation
	} else if vm != nil {
		r, err := vm.GetValidation(ctx, database, spec.Name)
		if err != nil {
			if engine.KindOf(err) == engine.KindUnsupported {
				unsupported = true
			} else {
				return Collection{}, false, fmt.Errorf("schemadiff: mongo: get validation for %s: %w", spec.Name, err)
			}
		} else {
			rule = r
		}
	}
	return Collection{Name: spec.Name, Capped: spec.Capped, Indexes: indexes, Validation: rule}, unsupported, nil
}

func normalizeMongo(s *Snapshot) {
	sort.Slice(s.Collections, func(i, j int) bool { return s.Collections[i].Name < s.Collections[j].Name })
	sort.Strings(s.Views)
	sort.Strings(s.TimeSeries)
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
