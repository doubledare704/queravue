package dashboard

// shape lists the keys core knows at one nesting level. Any other key of a
// file being replaced is carried over on save (ADR 0037 §7).
type shape struct {
	fields map[string]*shape
	elems  *shape
	byID   bool
}

func fields(f map[string]*shape) *shape { return &shape{fields: f} }

var (
	leaf         = &shape{}
	refreshShape = fields(map[string]*shape{"interval_seconds": leaf})
	sourceShape  = fields(map[string]*shape{
		"connection":  leaf,
		"saved_query": fields(map[string]*shape{"path": leaf}),
		"inline":      fields(map[string]*shape{"sql": leaf}),
	})
	chartShape = fields(map[string]*shape{
		"line": fields(map[string]*shape{"x_column": leaf, "y_columns": leaf, "series_column": leaf, "area": leaf}),
		"bar": fields(map[string]*shape{"category_column": leaf, "value_columns": leaf, "series_column": leaf,
			"orientation": leaf, "mode": leaf}),
		"pie": fields(map[string]*shape{"label_column": leaf, "value_column": leaf, "donut": leaf}),
		"kpi": fields(map[string]*shape{"value_column": leaf, "unit": leaf, "show_delta": leaf, "show_sparkline": leaf,
			"thresholds": {elems: fields(map[string]*shape{"at_least": leaf, "tone": leaf})}}),
		"table": fields(map[string]*shape{"columns": leaf}),
	})
	tileShape = fields(map[string]*shape{
		"id": leaf, "title": leaf, "source": sourceShape, "chart": chartShape,
		"accumulate":       fields(map[string]*shape{"enabled": leaf, "max_points": leaf}),
		"refresh_override": refreshShape,
		"layout":           fields(map[string]*shape{"x": leaf, "y": leaf, "w": leaf, "h": leaf}),
	})
	dashboardShape = fields(map[string]*shape{
		"format_version": leaf, "title": leaf, "description": leaf, "refresh": refreshShape,
		"tiles": {elems: tileShape, byID: true},
	})
)

// carryUnknown appends to dst the keys of old that sh does not know, then
// descends into the keys both sides hold.
func carryUnknown(dst, old *node, sh *shape) {
	if dst == nil || old == nil || sh == nil {
		return
	}
	switch {
	case dst.kind == kindObject && old.kind == kindObject:
		for _, om := range old.members {
			child, known := sh.fields[om.key]
			if !known {
				dst.members = append(dst.members, om)
				continue
			}
			carryUnknown(dst.get(om.key), om.val, child)
		}
	case dst.kind == kindArray && old.kind == kindArray && sh.elems != nil:
		carryElements(dst, old, sh)
	}
}

func carryElements(dst, old *node, sh *shape) {
	if !sh.byID {
		for i := 0; i < len(dst.items) && i < len(old.items); i++ {
			carryUnknown(dst.items[i], old.items[i], sh.elems)
		}
		return
	}
	byID := map[string]*node{}
	for _, item := range old.items {
		if id := idOf(item); id != "" && byID[id] == nil {
			byID[id] = item
		}
	}
	for _, item := range dst.items {
		carryUnknown(item, byID[idOf(item)], sh.elems)
	}
}

func idOf(n *node) string {
	if n.kind != kindObject {
		return ""
	}
	if id := n.get("id"); id != nil && id.kind == kindString {
		return id.text
	}
	return ""
}
