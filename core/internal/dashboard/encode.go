package dashboard

import (
	"strconv"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func uintNode(v uint32) *node { return number(strconv.FormatUint(uint64(v), 10)) }

func stringsNode(values []string) *node {
	items := make([]*node, len(values))
	for i, v := range values {
		items[i] = text(v)
	}
	return array(items...)
}

func encodeDashboard(d *queravuev1.Dashboard) *node {
	tiles := make([]*node, len(d.GetTiles()))
	for i, t := range d.GetTiles() {
		tiles[i] = encodeTile(t)
	}
	return object(
		field("format_version", uintNode(FormatVersion)),
		field("title", text(d.GetTitle())),
		field("description", text(d.GetDescription())),
		field("refresh", encodeRefresh(d.GetRefresh())),
		field("tiles", array(tiles...)),
	)
}

func encodeRefresh(r *queravuev1.RefreshPolicy) *node {
	return object(field("interval_seconds", uintNode(r.GetIntervalSeconds())))
}

func encodeTile(t *queravuev1.Tile) *node {
	n := object(
		field("id", text(t.GetId())),
		field("title", text(t.GetTitle())),
		field("source", encodeSource(t.GetSource())),
		field("chart", encodeChart(t.GetChart())),
	)
	if a := t.GetAccumulate(); a != nil {
		n.members = append(n.members, field("accumulate", object(
			field("enabled", literal(a.GetEnabled())), field("max_points", uintNode(a.GetMaxPoints())))))
	}
	if t.GetRefreshOverride() != nil {
		n.members = append(n.members, field("refresh_override", encodeRefresh(t.GetRefreshOverride())))
	}
	l := t.GetLayout()
	n.members = append(n.members, field("layout", object(
		field("x", uintNode(l.GetX())), field("y", uintNode(l.GetY())),
		field("w", uintNode(l.GetW())), field("h", uintNode(l.GetH())))))
	return n
}

func encodeSource(s *queravuev1.TileSource) *node {
	n := object(field("connection", text(s.GetConnection())))
	switch q := s.GetQuery().(type) {
	case *queravuev1.TileSource_SavedQuery:
		n.members = append(n.members, field("saved_query", object(field("path", text(q.SavedQuery.GetPath())))))
	case *queravuev1.TileSource_Inline:
		n.members = append(n.members, field("inline", object(field("sql", text(q.Inline.GetSql())))))
	}
	return n
}

func nameOf[E comparable](names map[string]E, v, fallback E) string {
	for name, candidate := range names {
		if candidate == v {
			return name
		}
	}
	for name, candidate := range names {
		if candidate == fallback {
			return name
		}
	}
	return ""
}

func encodeChart(c *queravuev1.ChartSpec) *node {
	switch k := c.GetKind().(type) {
	case *queravuev1.ChartSpec_Line:
		return object(field("line", object(
			field("x_column", text(k.Line.GetXColumn())), field("y_columns", stringsNode(k.Line.GetYColumns())),
			field("series_column", text(k.Line.GetSeriesColumn())), field("area", literal(k.Line.GetArea())))))
	case *queravuev1.ChartSpec_Bar:
		b := k.Bar
		return object(field("bar", object(
			field("category_column", text(b.GetCategoryColumn())), field("value_columns", stringsNode(b.GetValueColumns())),
			field("series_column", text(b.GetSeriesColumn())),
			field("orientation", text(nameOf(orientationNames, b.GetOrientation(), queravuev1.BarOrientation_BAR_ORIENTATION_VERTICAL))),
			field("mode", text(nameOf(barModeNames, b.GetMode(), queravuev1.BarMode_BAR_MODE_GROUPED))))))
	case *queravuev1.ChartSpec_Pie:
		return object(field("pie", object(
			field("label_column", text(k.Pie.GetLabelColumn())), field("value_column", text(k.Pie.GetValueColumn())),
			field("donut", literal(k.Pie.GetDonut())))))
	case *queravuev1.ChartSpec_Kpi:
		return object(field("kpi", encodeKpi(k.Kpi)))
	case *queravuev1.ChartSpec_Table:
		return object(field("table", object(field("columns", stringsNode(k.Table.GetColumns())))))
	}
	return object()
}

func encodeKpi(k *queravuev1.KpiChart) *node {
	thresholds := make([]*node, len(k.GetThresholds()))
	for i, t := range k.GetThresholds() {
		thresholds[i] = object(
			field("at_least", number(strconv.FormatFloat(t.GetAtLeast(), 'g', -1, 64))),
			field("tone", text(nameOf(toneNames, t.GetTone(), queravuev1.ThresholdTone_THRESHOLD_TONE_UNSPECIFIED))))
	}
	return object(
		field("value_column", text(k.GetValueColumn())), field("unit", text(k.GetUnit())),
		field("show_delta", literal(k.GetShowDelta())), field("show_sparkline", literal(k.GetShowSparkline())),
		field("thresholds", array(thresholds...)))
}
