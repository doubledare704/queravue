package datacompare

import (
	"context"
	"fmt"
	"slices"
	"strings"

	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/engine"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Side is one side of a proposal: the endpoint plus the namespace whose tables are listed.
type Side struct {
	Endpoint
	Database string
	Schema   string
}

// Refusal is a matched table pair that cannot be compared, with the reason.
type Refusal struct {
	Table string
	Err   error
}

// Proposal is the table pairs worth comparing and the matches that were refused.
type Proposal struct {
	Pairs   []*pb.TablePair
	Refused []Refusal
}

// Propose matches the tables of two sides by name and picks each pair's key.
// A pair is proposed only if StartDataDiff would accept it.
func Propose(ctx context.Context, source, target Side, limit int) (Proposal, error) {
	if source.Dialect == nil && target.Dialect == nil {
		return proposeCollections(ctx, source, target, limit)
	}
	if source.Dialect == nil || target.Dialect == nil {
		return Proposal{}, fmt.Errorf("%w: add collection pairs by name, tables cannot be matched across SQL and document stores", errUnsupported)
	}
	sourceNames, err := listTables(ctx, source)
	if err != nil {
		return Proposal{}, err
	}
	targetNames, err := listTables(ctx, target)
	if err != nil {
		return Proposal{}, err
	}
	var proposal Proposal
	matches := matchTables(sourceNames, targetNames)
	if len(matches) > limit {
		proposal.Refused = append(proposal.Refused, Refusal{Err: fmt.Errorf("%w: %d more matching tables were not proposed", datadiff.ErrInvalid, len(matches)-limit)})
		matches = matches[:limit]
	}
	for _, match := range matches {
		spec, err := proposePair(ctx, source, target, match)
		if err != nil {
			proposal.Refused = append(proposal.Refused, Refusal{Table: match.source, Err: err})
			continue
		}
		proposal.Pairs = append(proposal.Pairs, spec)
	}
	return proposal, nil
}

func proposeCollections(ctx context.Context, source, target Side, limit int) (Proposal, error) {
	sourceNames, err := listCollections(ctx, source)
	if err != nil {
		return Proposal{}, err
	}
	targetNames, err := listCollections(ctx, target)
	if err != nil {
		return Proposal{}, err
	}
	var proposal Proposal
	var matched []string
	for _, name := range sourceNames {
		if slices.Contains(targetNames, name) {
			matched = append(matched, name)
		}
	}
	if len(matched) > limit {
		proposal.Refused = append(proposal.Refused, Refusal{Err: fmt.Errorf("%w: %d more matching collections were not proposed", datadiff.ErrInvalid, len(matched)-limit)})
		matched = matched[:limit]
	}
	for _, name := range matched {
		proposal.Pairs = append(proposal.Pairs, &pb.TablePair{
			Source:     &pb.TableRef{Table: name},
			Target:     &pb.TableRef{Table: name},
			KeyColumns: []string{"_id"},
		})
	}
	return proposal, nil
}

func listCollections(ctx context.Context, side Side) ([]string, error) {
	cm, ok := engine.As[engine.CollectionManager](side.Conn)
	if !ok {
		return nil, fmt.Errorf("%w: add collection pairs by name, engine cannot list collections", errUnsupported)
	}
	ctx, finish, err := side.Begin(ctx)
	if err != nil {
		return nil, err
	}
	defer finish()
	specs, err := cm.ListCollections(ctx, side.Database)
	if err != nil {
		return nil, fmt.Errorf("%w: cannot list collections", datadiff.ErrInvalid)
	}
	var names []string
	for _, spec := range specs {
		if spec.Type == engine.ObjectTypeView || strings.HasPrefix(spec.Name, "system.") {
			continue
		}
		names = append(names, spec.Name)
	}
	slices.Sort(names)
	return names, nil
}

type tableMatch struct{ source, target string }

func listTables(ctx context.Context, side Side) ([]string, error) {
	inspector, ok := engine.As[engine.SchemaInspector](side.Conn)
	if !ok {
		return nil, fmt.Errorf("%w: engine cannot list tables", errUnsupported)
	}
	ctx, finish, err := side.Begin(ctx)
	if err != nil {
		return nil, err
	}
	defer finish()
	objects, err := inspector.ListObjects(ctx, side.Database, side.Schema)
	if err != nil {
		return nil, fmt.Errorf("%w: cannot list tables", datadiff.ErrInvalid)
	}
	var names []string
	for _, object := range objects {
		if object.Type == engine.ObjectTypeTable {
			names = append(names, object.Name)
		}
	}
	slices.Sort(names)
	return names, nil
}

// matchTables pairs equal names first, then names that differ only in case when that is unambiguous.
func matchTables(source, target []string) []tableMatch {
	var matches []tableMatch
	var sourceLeft, targetLeft []string
	for _, name := range source {
		if slices.Contains(target, name) {
			matches = append(matches, tableMatch{name, name})
		} else {
			sourceLeft = append(sourceLeft, name)
		}
	}
	for _, name := range target {
		if !slices.Contains(source, name) {
			targetLeft = append(targetLeft, name)
		}
	}
	for _, name := range sourceLeft {
		if other, ok := uniqueFold(name, sourceLeft, targetLeft); ok {
			matches = append(matches, tableMatch{name, other})
		}
	}
	slices.SortFunc(matches, func(a, b tableMatch) int { return strings.Compare(a.source, b.source) })
	return matches
}

// uniqueFold returns the one candidate equal to name ignoring case, provided name itself is the only such name in own.
func uniqueFold(name string, own, candidates []string) (string, bool) {
	same := func(other string) bool { return strings.EqualFold(other, name) }
	if len(filter(own, same)) != 1 {
		return "", false
	}
	found := filter(candidates, same)
	if len(found) != 1 {
		return "", false
	}
	return found[0], true
}

func filter(names []string, keep func(string) bool) []string {
	var kept []string
	for _, name := range names {
		if keep(name) {
			kept = append(kept, name)
		}
	}
	return kept
}

func proposePair(ctx context.Context, source, target Side, match tableMatch) (*pb.TablePair, error) {
	var tables [2]datadiff.Table
	for i, side := range []Side{source, target} {
		endpoint := side.Endpoint
		endpoint.Table = &pb.TableRef{Database: side.Database, Schema: side.Schema, Table: []string{match.source, match.target}[i]}
		table, err := describe(ctx, endpoint)
		if err != nil {
			return nil, err
		}
		tables[i] = table
	}
	spec := &pb.TablePair{
		Source:    &pb.TableRef{Table: match.source},
		Target:    &pb.TableRef{Table: match.target},
		ColumnMap: caseOnlyColumnMap(tables[datadiff.Source], tables[datadiff.Target]),
	}
	resolved, err := datadiff.ResolvePair(spec, source.EngineID, target.EngineID, tables[datadiff.Source], tables[datadiff.Target])
	if err != nil {
		return nil, err
	}
	if err := validateKeys(resolved, source.EngineID, target.EngineID); err != nil {
		return nil, err
	}
	for _, key := range resolved.Key {
		spec.KeyColumns = append(spec.KeyColumns, key.Source)
	}
	return spec, nil
}

// caseOnlyColumnMap maps source columns to target columns that differ only in case, when no exact match exists.
func caseOnlyColumnMap(source, target datadiff.Table) map[string]string {
	targetNames := make([]string, len(target.Columns))
	for i, col := range target.Columns {
		targetNames[i] = col.Name
	}
	sourceNames := make([]string, len(source.Columns))
	for i, col := range source.Columns {
		sourceNames[i] = col.Name
	}
	mapping := map[string]string{}
	for _, name := range sourceNames {
		if slices.Contains(targetNames, name) {
			continue
		}
		if other, ok := uniqueFold(name, sourceNames, targetNames); ok && !slices.Contains(sourceNames, other) {
			mapping[name] = other
		}
	}
	if len(mapping) == 0 {
		return nil
	}
	return mapping
}
