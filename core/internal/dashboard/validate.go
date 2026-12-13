package dashboard

import (
	"fmt"
	"math"
	"path"
	"strings"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

// Validate checks d against the schema and limits of ADR 0037 §10.
func Validate(d *queravuev1.Dashboard) *Error {
	if len(d.GetTiles()) > MaxTiles {
		return invalid("tiles: at most %d tiles", MaxTiles)
	}
	firstByID := map[string]int{}
	for i, t := range d.GetTiles() {
		p := fmt.Sprintf("tiles[%d]", i)
		if t.GetId() == "" {
			return invalid("%s.id: required", p)
		}
		if first, dup := firstByID[t.GetId()]; dup {
			return invalid("%s.id: same id as tiles[%d]", p, first)
		}
		firstByID[t.GetId()] = i
		if err := validateTile(t, p); err != nil {
			return err
		}
	}
	return nil
}

func validateTile(t *queravuev1.Tile, p string) *Error {
	if err := validateSource(t.GetSource(), p+".source"); err != nil {
		return err
	}
	if t.GetChart().GetKind() == nil {
		return invalid("%s.chart: needs one of line, bar, pie, kpi or table", p)
	}
	if a := t.GetAccumulate(); a.GetMaxPoints() > MaxAccumulatePoints {
		return invalid("%s.accumulate.max_points: at most %d", p, MaxAccumulatePoints)
	}
	if err := validateKpi(t.GetChart().GetKpi(), p+".chart.kpi"); err != nil {
		return err
	}
	return validateLayout(t.GetLayout(), p+".layout")
}

func validateKpi(k *queravuev1.KpiChart, p string) *Error {
	if len(k.GetThresholds()) > MaxThresholds {
		return invalid("%s.thresholds: at most %d", p, MaxThresholds)
	}
	for i, th := range k.GetThresholds() {
		if math.IsNaN(th.GetAtLeast()) || math.IsInf(th.GetAtLeast(), 0) {
			return invalid("%s.thresholds[%d].at_least: must be a finite number", p, i)
		}
	}
	return nil
}

func validateLayout(l *queravuev1.Layout, p string) *Error {
	switch {
	case l == nil:
		return invalid("%s: required", p)
	case l.GetW() < MinTileWidth:
		return invalid("%s.w: at least %d", p, MinTileWidth)
	case l.GetH() < MinTileHeight:
		return invalid("%s.h: at least %d", p, MinTileHeight)
	case uint64(l.GetX())+uint64(l.GetW()) > GridColumns:
		return invalid("%s: x + w is at most %d", p, GridColumns)
	}
	return nil
}

func validateSource(s *queravuev1.TileSource, p string) *Error {
	switch q := s.GetQuery().(type) {
	case *queravuev1.TileSource_SavedQuery:
		return validateSavedQueryPath(q.SavedQuery.GetPath(), p+".saved_query.path")
	case *queravuev1.TileSource_Inline:
		if strings.TrimSpace(q.Inline.GetSql()) == "" {
			return invalid("%s.inline.sql: required", p)
		}
		return nil
	}
	return invalid("%s: needs saved_query or inline", p)
}

func validateSavedQueryPath(p, field string) *Error {
	if err := validateRelativePath(p, field); err != nil {
		return err
	}
	switch {
	case strings.HasSuffix(p, ".mongo.js"):
		return newError(queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE, "%s: a .mongo.js script cannot back a tile", field)
	case !strings.HasSuffix(p, ".sql"):
		return invalid("%s: must be a .sql file", field)
	}
	return nil
}

func validateRelativePath(p, field string) *Error {
	if p == "" || path.IsAbs(p) || strings.ContainsAny(p, "\\\x00:") || path.Clean(p) != p || p == ".." || strings.HasPrefix(p, "../") {
		return invalid("%s: must be a clean path relative to the dashboard's root", field)
	}
	return nil
}
