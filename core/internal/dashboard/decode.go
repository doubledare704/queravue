package dashboard

import (
	"fmt"
	"math"
	"strconv"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

type decoder struct{ err *Error }

func (d *decoder) fail(path, msg string) {
	if d.err == nil {
		d.err = invalid("%s: %s", path, msg)
	}
}

func (d *decoder) object(n *node, path string) map[string]*node {
	if n == nil {
		return nil
	}
	if n.kind != kindObject {
		d.fail(path, "expected an object")
		return nil
	}
	m := make(map[string]*node, len(n.members))
	for _, mem := range n.members {
		m[mem.key] = mem.val
	}
	return m
}

func (d *decoder) str(m map[string]*node, key, path string) string {
	v := m[key]
	if v == nil {
		return ""
	}
	if v.kind != kindString {
		d.fail(path+"."+key, "expected a string")
		return ""
	}
	return v.text
}

func (d *decoder) uint(m map[string]*node, key, path string) uint32 {
	v := m[key]
	if v == nil {
		return 0
	}
	n, err := strconv.ParseUint(v.text, 10, 32)
	if v.kind != kindNumber || err != nil {
		d.fail(path+"."+key, "expected a whole number from 0 to 4294967295")
		return 0
	}
	return uint32(n)
}

func (d *decoder) float(m map[string]*node, key, path string) float64 {
	v := m[key]
	if v == nil {
		return 0
	}
	f, err := strconv.ParseFloat(v.text, 64)
	if v.kind != kindNumber || err != nil || math.IsInf(f, 0) || math.IsNaN(f) {
		d.fail(path+"."+key, "expected a number")
		return 0
	}
	return f
}

func (d *decoder) flag(m map[string]*node, key, path string) bool {
	v := m[key]
	if v == nil {
		return false
	}
	if v.kind != kindLiteral || (v.text != "true" && v.text != "false") {
		d.fail(path+"."+key, "expected true or false")
		return false
	}
	return v.text == "true"
}

func (d *decoder) list(m map[string]*node, key, path string, limit int) []*node {
	v := m[key]
	if v == nil {
		return nil
	}
	if v.kind != kindArray {
		d.fail(path+"."+key, "expected a list")
		return nil
	}
	if len(v.items) > limit {
		d.fail(path+"."+key, fmt.Sprintf("more than %d entries", limit))
		return nil
	}
	return v.items
}

func (d *decoder) strings(m map[string]*node, key, path string) []string {
	var out []string
	for i, item := range d.list(m, key, path, MaxFileBytes) {
		if item.kind != kindString {
			d.fail(fmt.Sprintf("%s.%s[%d]", path, key, i), "expected a string")
			return nil
		}
		out = append(out, item.text)
	}
	return out
}

func (d *decoder) dashboard(root *node) *queravuev1.Dashboard {
	m := d.object(root, "dashboard")
	out := &queravuev1.Dashboard{
		FormatVersion: d.uint(m, "format_version", ""),
		Title:         d.str(m, "title", ""),
		Description:   d.str(m, "description", ""),
		Refresh:       d.refresh(m["refresh"], "refresh"),
	}
	for i, t := range d.list(m, "tiles", "", MaxTiles) {
		out.Tiles = append(out.Tiles, d.tile(t, fmt.Sprintf("tiles[%d]", i)))
	}
	return out
}

func (d *decoder) refresh(n *node, path string) *queravuev1.RefreshPolicy {
	m := d.object(n, path)
	if n == nil {
		return nil
	}
	return &queravuev1.RefreshPolicy{IntervalSeconds: d.uint(m, "interval_seconds", path)}
}

func (d *decoder) tile(n *node, path string) *queravuev1.Tile {
	m := d.object(n, path)
	t := &queravuev1.Tile{
		Id:              d.str(m, "id", path),
		Title:           d.str(m, "title", path),
		Source:          d.source(m["source"], path+".source"),
		Chart:           d.chart(m["chart"], path+".chart"),
		RefreshOverride: d.refresh(m["refresh_override"], path+".refresh_override"),
	}
	if a := m["accumulate"]; a != nil {
		am := d.object(a, path+".accumulate")
		t.Accumulate = &queravuev1.AccumulatePolicy{Enabled: d.flag(am, "enabled", path+".accumulate"), MaxPoints: d.uint(am, "max_points", path+".accumulate")}
	}
	if l := m["layout"]; l != nil {
		lm := d.object(l, path+".layout")
		p := path + ".layout"
		t.Layout = &queravuev1.Layout{X: d.uint(lm, "x", p), Y: d.uint(lm, "y", p), W: d.uint(lm, "w", p), H: d.uint(lm, "h", p)}
	}
	return t
}

func (d *decoder) source(n *node, path string) *queravuev1.TileSource {
	if n == nil {
		return nil
	}
	m := d.object(n, path)
	src := &queravuev1.TileSource{Connection: d.str(m, "connection", path)}
	saved, inline := m["saved_query"], m["inline"]
	if saved != nil && inline != nil {
		d.fail(path, "has both saved_query and inline")
	}
	if saved != nil {
		src.Query = &queravuev1.TileSource_SavedQuery{SavedQuery: &queravuev1.SavedQueryRef{Path: d.str(d.object(saved, path+".saved_query"), "path", path+".saved_query")}}
	}
	if inline != nil {
		src.Query = &queravuev1.TileSource_Inline{Inline: &queravuev1.InlineQuery{Sql: d.str(d.object(inline, path+".inline"), "sql", path+".inline")}}
	}
	return src
}

func (d *decoder) chart(n *node, path string) *queravuev1.ChartSpec {
	if n == nil {
		return nil
	}
	m := d.object(n, path)
	spec := &queravuev1.ChartSpec{}
	kinds := 0
	for _, key := range chartKinds {
		v := m[key]
		if v == nil {
			continue
		}
		kinds++
		p := path + "." + key
		km := d.object(v, p)
		switch key {
		case "line":
			spec.Kind = &queravuev1.ChartSpec_Line{Line: &queravuev1.LineChart{
				XColumn: d.str(km, "x_column", p), YColumns: d.strings(km, "y_columns", p),
				SeriesColumn: d.str(km, "series_column", p), Area: d.flag(km, "area", p)}}
		case "bar":
			spec.Kind = &queravuev1.ChartSpec_Bar{Bar: &queravuev1.BarChart{
				CategoryColumn: d.str(km, "category_column", p), ValueColumns: d.strings(km, "value_columns", p),
				SeriesColumn: d.str(km, "series_column", p),
				Orientation:  parseEnum(d, km, "orientation", p, orientationNames, queravuev1.BarOrientation_BAR_ORIENTATION_UNSPECIFIED),
				Mode:         parseEnum(d, km, "mode", p, barModeNames, queravuev1.BarMode_BAR_MODE_UNSPECIFIED)}}
		case "pie":
			spec.Kind = &queravuev1.ChartSpec_Pie{Pie: &queravuev1.PieChart{
				LabelColumn: d.str(km, "label_column", p), ValueColumn: d.str(km, "value_column", p), Donut: d.flag(km, "donut", p)}}
		case "kpi":
			spec.Kind = &queravuev1.ChartSpec_Kpi{Kpi: d.kpi(km, p)}
		case "table":
			spec.Kind = &queravuev1.ChartSpec_Table{Table: &queravuev1.TableChart{Columns: d.strings(km, "columns", p)}}
		}
	}
	if kinds > 1 {
		d.fail(path, "has more than one chart type")
	}
	return spec
}

func (d *decoder) kpi(m map[string]*node, p string) *queravuev1.KpiChart {
	k := &queravuev1.KpiChart{
		ValueColumn: d.str(m, "value_column", p), Unit: d.str(m, "unit", p),
		ShowDelta: d.flag(m, "show_delta", p), ShowSparkline: d.flag(m, "show_sparkline", p),
	}
	for i, t := range d.list(m, "thresholds", p, MaxThresholds) {
		tp := fmt.Sprintf("%s.thresholds[%d]", p, i)
		tm := d.object(t, tp)
		k.Thresholds = append(k.Thresholds, &queravuev1.KpiThreshold{
			AtLeast: d.float(tm, "at_least", tp),
			Tone:    parseEnum(d, tm, "tone", tp, toneNames, queravuev1.ThresholdTone_THRESHOLD_TONE_UNSPECIFIED),
		})
	}
	return k
}

func parseEnum[E ~int32](d *decoder, m map[string]*node, key, path string, names map[string]E, zero E) E {
	name := d.str(m, key, path)
	if name == "" {
		return zero
	}
	v, ok := names[name]
	if !ok {
		d.fail(path+"."+key, "unknown value")
	}
	return v
}
