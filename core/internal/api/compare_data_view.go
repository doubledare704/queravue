package api

import (
	"context"
	"encoding/hex"
	"fmt"
	"strconv"
	"strings"

	"github.com/doubledare704/queravue/core/internal/datacompare"
	"github.com/doubledare704/queravue/core/internal/datadiff"
	"github.com/doubledare704/queravue/core/internal/dataformat"
	pb "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

const (
	defaultDiffPage = 200
	maxDiffPage     = 1000
	maxRowPairKeys  = 500
)

var diffKinds = map[int]pb.DiffRowKind{
	datadiff.KindOnlySource: pb.DiffRowKind_DIFF_ROW_KIND_ONLY_SOURCE,
	datadiff.KindOnlyTarget: pb.DiffRowKind_DIFF_ROW_KIND_ONLY_TARGET,
	datadiff.KindChanged:    pb.DiffRowKind_DIFF_ROW_KIND_CHANGED,
}

func invalidData(msg string) *pb.CompareError {
	return compareError(pb.CompareErrorKind_COMPARE_ERROR_KIND_INVALID, msg, "")
}

func (d *dataDiff) pair(index uint32) (datacompare.Pair, *pb.CompareError) {
	if int(index) >= len(d.pairs) {
		return nil, invalidData("no such table pair in this diff")
	}
	return d.pairs[index], nil
}

func diffKindFilter(kind pb.DiffRowKind) int {
	for stored, wire := range diffKinds {
		if wire == kind {
			return stored
		}
	}
	return 0
}

func formatPageToken(row datadiff.DiffRow) string {
	return fmt.Sprintf("%d:%x", row.Span, row.Key)
}

func parsePageToken(token string) (*datadiff.DiffRow, bool) {
	if token == "" {
		return nil, true
	}
	span, key, ok := strings.Cut(token, ":")
	n, err := strconv.ParseUint(span, 10, 32)
	if !ok || err != nil {
		return nil, false
	}
	raw, err := hex.DecodeString(key)
	if err != nil {
		return nil, false
	}
	return &datadiff.DiffRow{Span: uint32(n), Key: raw}, true
}

// ListDiffRows implements the RPC.
func (s *CompareService) ListDiffRows(ctx context.Context, req *pb.ListDiffRowsRequest) (*pb.ListDiffRowsResponse, error) {
	d, err := s.dataDiff(req.GetDiffId())
	if err != nil {
		return nil, err
	}
	pair, cerr := d.pair(req.GetPair())
	if cerr != nil {
		return &pb.ListDiffRowsResponse{Error: cerr}, nil
	}
	after, ok := parsePageToken(req.GetPageToken())
	if !ok {
		return &pb.ListDiffRowsResponse{Error: invalidData("bad page token")}, nil
	}
	query := datadiff.ListQuery{Pair: req.GetPair(), Kind: diffKindFilter(req.GetKind()), After: after}
	if filter := req.GetKeyFilter().GetValues(); len(filter) > 0 {
		if query.Key, err = pair.EncodeKey(filter); err != nil {
			return &pb.ListDiffRowsResponse{Error: invalidData("the key does not fit the pair's key columns")}, nil
		}
	}
	size := int(req.GetPageSize())
	if size <= 0 {
		size = defaultDiffPage
	}
	size = min(size, maxDiffPage)
	query.Limit = size + 1
	rows, err := d.store.ListDiff(ctx, query)
	if err != nil {
		return &pb.ListDiffRowsResponse{Error: dataError(s.log, err)}, nil
	}
	resp := &pb.ListDiffRowsResponse{}
	if len(rows) > size {
		resp.NextPageToken = formatPageToken(rows[size-1])
		rows = rows[:size]
	}
	for _, row := range rows {
		text, err := datadiff.KeyText(row.Key)
		if err != nil {
			return &pb.ListDiffRowsResponse{Error: dataError(s.log, err)}, nil
		}
		resp.Rows = append(resp.Rows, &pb.DiffRowRef{Key: &pb.KeyValues{Values: text}, Kind: diffKinds[row.Kind]})
	}
	return resp, nil
}

// GetRowPairs implements the RPC.
func (s *CompareService) GetRowPairs(ctx context.Context, req *pb.GetRowPairsRequest) (*pb.GetRowPairsResponse, error) {
	d, err := s.dataDiff(req.GetDiffId())
	if err != nil {
		return nil, err
	}
	pair, cerr := d.pair(req.GetPair())
	if cerr != nil {
		return &pb.GetRowPairsResponse{Error: cerr}, nil
	}
	if len(req.GetKeys()) > maxRowPairKeys {
		return &pb.GetRowPairsResponse{Error: invalidData("ask for at most 500 rows at a time")}, nil
	}
	keys := make([][]string, len(req.GetKeys()))
	for i, key := range req.GetKeys() {
		keys[i] = key.GetValues()
	}
	var rows [2]map[string]datacompare.Row
	for side := range rows {
		if rows[side], err = pair.Rows(ctx, datadiff.Side(side), keys); err != nil {
			return &pb.GetRowPairsResponse{Error: dataError(s.log, err)}, nil
		}
	}
	resp := &pb.GetRowPairsResponse{}
	for i, key := range keys {
		source, hasSource := rows[datadiff.Source][datacompare.KeyID(key)]
		target, hasTarget := rows[datadiff.Target][datacompare.KeyID(key)]
		out := &pb.RowPair{Key: req.GetKeys()[i], Source: rowSide(source, hasSource), Target: rowSide(target, hasTarget)}
		if hasSource && hasTarget {
			differing := pair.Differing(source, target)
			out.Source.DifferingColumns, out.Target.DifferingColumns = differing, differing
		}
		resp.Pairs = append(resp.Pairs, out)
	}
	return resp, nil
}

func rowSide(row datacompare.Row, present bool) *pb.RowSide {
	side := &pb.RowSide{Present: present, Columns: row.Names}
	for _, value := range row.Values {
		side.Values = append(side.Values, dataformat.ValueText(value))
	}
	return side
}
