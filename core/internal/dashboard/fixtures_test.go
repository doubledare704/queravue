package dashboard

import (
	"crypto/sha256"
	"encoding/hex"
	"flag"
	"os"
	"path/filepath"
	"strings"
	"testing"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

var updateGolden = flag.Bool("update", false, "rewrite golden files")

func goldenCheck(t *testing.T, name string, got []byte) {
	t.Helper()
	path := filepath.Join("testdata", name)
	if *updateGolden {
		if err := os.WriteFile(path, got, 0o644); err != nil {
			t.Fatal(err)
		}
	}
	want, err := os.ReadFile(path)
	if err != nil {
		t.Fatal(err)
	}
	if string(got) != string(want) {
		t.Errorf("%s differs from the encoder output:\n%s", name, got)
	}
}

func tile(id string, x, y uint32, chart *queravuev1.ChartSpec) *queravuev1.Tile {
	return &queravuev1.Tile{
		Id: id, Title: "Tile " + id, Chart: chart,
		Source: &queravuev1.TileSource{Connection: "local-pg", Query: &queravuev1.TileSource_SavedQuery{SavedQuery: &queravuev1.SavedQueryRef{Path: "queries/" + id + ".sql"}}},
		Layout: &queravuev1.Layout{X: x, Y: y, W: 4, H: 3},
	}
}

func lineChart() *queravuev1.ChartSpec {
	return &queravuev1.ChartSpec{Kind: &queravuev1.ChartSpec_Line{Line: &queravuev1.LineChart{XColumn: "ts", YColumns: []string{"a", "b"}, Area: true}}}
}

func fullDashboard() *queravuev1.Dashboard {
	line := tile("line", 0, 0, lineChart())
	line.Accumulate = &queravuev1.AccumulatePolicy{Enabled: true, MaxPoints: 240}
	line.RefreshOverride = &queravuev1.RefreshPolicy{IntervalSeconds: 5}
	bar := tile("bar", 4, 0, &queravuev1.ChartSpec{Kind: &queravuev1.ChartSpec_Bar{Bar: &queravuev1.BarChart{
		CategoryColumn: "k", ValueColumns: []string{"v"}, Orientation: queravuev1.BarOrientation_BAR_ORIENTATION_HORIZONTAL, Mode: queravuev1.BarMode_BAR_MODE_STACKED}}})
	pie := tile("pie", 8, 0, &queravuev1.ChartSpec{Kind: &queravuev1.ChartSpec_Pie{Pie: &queravuev1.PieChart{LabelColumn: "l", ValueColumn: "v", Donut: true}}})
	kpi := tile("kpi", 0, 3, &queravuev1.ChartSpec{Kind: &queravuev1.ChartSpec_Kpi{Kpi: &queravuev1.KpiChart{
		ValueColumn: "n", Unit: "ms", ShowDelta: true, Thresholds: []*queravuev1.KpiThreshold{
			{AtLeast: 0, Tone: queravuev1.ThresholdTone_THRESHOLD_TONE_POSITIVE}, {AtLeast: 99.5, Tone: queravuev1.ThresholdTone_THRESHOLD_TONE_CRITICAL}}}}})
	table := tile("table", 4, 3, &queravuev1.ChartSpec{Kind: &queravuev1.ChartSpec_Table{Table: &queravuev1.TableChart{Columns: []string{"id", "name"}}}})
	table.Source = &queravuev1.TileSource{Connection: "local-pg", Query: &queravuev1.TileSource_Inline{Inline: &queravuev1.InlineQuery{Sql: "SELECT id, name FROM t WHERE a < 1 AND b > \"x\"\n"}}}
	return &queravuev1.Dashboard{
		FormatVersion: 1, Title: "Overview", Description: "Everything <at> a glance",
		Refresh: &queravuev1.RefreshPolicy{IntervalSeconds: 30},
		Tiles:   []*queravuev1.Tile{line, bar, pie, kpi, table},
	}
}

func mustEncode(t *testing.T, d *queravuev1.Dashboard, previous []byte) []byte {
	t.Helper()
	out, err := Encode(d, previous)
	if err != nil {
		t.Fatalf("encode: %v", err)
	}
	return out
}

func mustDecode(t *testing.T, data []byte) *Decoded {
	t.Helper()
	d, err := Decode(data)
	if err != nil {
		t.Fatalf("decode: %v", err)
	}
	return d
}

func hashHex(b []byte) string {
	sum := sha256.Sum256(b)
	return hex.EncodeToString(sum[:])
}

func containsAll(s string, parts ...string) bool {
	for _, p := range parts {
		if !strings.Contains(s, p) {
			return false
		}
	}
	return true
}
