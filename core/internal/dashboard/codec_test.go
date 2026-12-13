package dashboard

import (
	"bytes"
	"fmt"
	"math"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"google.golang.org/protobuf/proto"

	queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"
)

func TestEncoderGolden(t *testing.T) {
	goldenCheck(t, "full.qvdash.json", mustEncode(t, fullDashboard(), nil))
	empty := &queravuev1.Dashboard{FormatVersion: 1, Title: "Empty"}
	goldenCheck(t, "empty.qvdash.json", mustEncode(t, empty, nil))
}

func TestRoundTripIsByteStable(t *testing.T) {
	for _, name := range []string{"full.qvdash.json", "empty.qvdash.json", "unknown_keys.qvdash.json"} {
		data, err := os.ReadFile(filepath.Join("testdata", name))
		if err != nil {
			t.Fatal(err)
		}
		again := mustEncode(t, mustDecode(t, data).Dashboard, data)
		if !bytes.Equal(again, data) {
			t.Errorf("%s changed on load and save:\n%s", name, again)
		}
	}
}

func TestDecodeThenEncodeKeepsTheMessage(t *testing.T) {
	want := fullDashboard()
	got := mustDecode(t, mustEncode(t, want, nil)).Dashboard
	if !proto.Equal(got, want) {
		t.Errorf("decoded %v, want %v", got, want)
	}
}

func TestUnknownKeysSurviveAtEveryLevel(t *testing.T) {
	data, err := os.ReadFile(filepath.Join("testdata", "unknown_keys.qvdash.json"))
	if err != nil {
		t.Fatal(err)
	}
	dash := mustDecode(t, data).Dashboard
	dash.Title = "Renamed"
	dash.Tiles[0], dash.Tiles[1] = dash.Tiles[1], dash.Tiles[0]
	out := string(mustEncode(t, dash, data))
	for _, want := range []string{`"x_top": 1`, `"x_refresh": true`, `"x_tile": "kept"`, `"x_source": 2`, `"x_path": 3`, `"x_chart": 4`, `"x_line": 5`, `"x_layout": 6`, `"x_threshold": 7`, `"x_second": 8`} {
		if !strings.Contains(out, want) {
			t.Errorf("lost %s in:\n%s", want, out)
		}
	}
	if strings.Index(out, `"x_second": 8`) > strings.Index(out, `"x_tile": "kept"`) {
		t.Error("tile unknown keys were not matched by tile id after reordering")
	}
	if strings.Index(out, `"x_top": 1`) < strings.Index(out, `"tiles"`) {
		t.Error("unknown top-level keys must come after the known keys")
	}
}

func TestRemovedKnownKeyIsNotCarriedBack(t *testing.T) {
	data := mustEncode(t, fullDashboard(), nil)
	dash := mustDecode(t, data).Dashboard
	dash.Description = ""
	dash.Tiles[0].Accumulate = nil
	out := mustEncode(t, dash, data)
	if bytes.Contains(out, []byte("max_points")) || bytes.Contains(out, []byte("Everything")) {
		t.Errorf("a cleared field came back:\n%s", out)
	}
}

func TestFutureVersionIsReadOnly(t *testing.T) {
	data := []byte(`{"format_version": 2, "title": "Future", "tiles": [{"id": "a", "chart": {"heatmap": {}}}]}`)
	got := mustDecode(t, data)
	if !got.ReadOnly || got.Dashboard.GetTitle() != "Future" {
		t.Fatalf("decoded = %+v", got)
	}
	_, err := Encode(&queravuev1.Dashboard{FormatVersion: 2, Title: "x"}, nil)
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_VERSION)
	_, err = Encode(&queravuev1.Dashboard{FormatVersion: 1, Title: "x"}, data)
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_VERSION)
}

func wantKind(t *testing.T, err *Error, kind queravuev1.DashboardErrorKind) {
	t.Helper()
	if err == nil || err.Kind != kind {
		t.Fatalf("error = %v, want kind %v", err, kind)
	}
}

func TestValidationNamesTheField(t *testing.T) {
	invalidKind := queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID
	tests := []struct {
		name   string
		mutate func(d *queravuev1.Dashboard)
		kind   queravuev1.DashboardErrorKind
		field  string
	}{
		{"duplicate id", func(d *queravuev1.Dashboard) { d.Tiles[1].Id = d.Tiles[0].Id }, invalidKind, "tiles[1].id"},
		{"empty id", func(d *queravuev1.Dashboard) { d.Tiles[2].Id = "" }, invalidKind, "tiles[2].id"},
		{"too narrow", func(d *queravuev1.Dashboard) { d.Tiles[0].Layout.W = 1 }, invalidKind, "tiles[0].layout.w"},
		{"too short", func(d *queravuev1.Dashboard) { d.Tiles[0].Layout.H = 1 }, invalidKind, "tiles[0].layout.h"},
		{"past the grid", func(d *queravuev1.Dashboard) { d.Tiles[0].Layout.X, d.Tiles[0].Layout.W = 10, 3 }, invalidKind, "tiles[0].layout"},
		{"overflowing x", func(d *queravuev1.Dashboard) { d.Tiles[0].Layout.X = 1<<32 - 1 }, invalidKind, "tiles[0].layout"},
		{"no layout", func(d *queravuev1.Dashboard) { d.Tiles[0].Layout = nil }, invalidKind, "tiles[0].layout"},
		{"too many points", func(d *queravuev1.Dashboard) { d.Tiles[0].Accumulate.MaxPoints = MaxAccumulatePoints + 1 }, invalidKind, "tiles[0].accumulate.max_points"},
		{"no chart", func(d *queravuev1.Dashboard) { d.Tiles[0].Chart = nil }, invalidKind, "tiles[0].chart"},
		{"no query", func(d *queravuev1.Dashboard) { d.Tiles[0].Source.Query = nil }, invalidKind, "tiles[0].source"},
		{"empty inline", func(d *queravuev1.Dashboard) {
			d.Tiles[4].Source.Query = &queravuev1.TileSource_Inline{Inline: &queravuev1.InlineQuery{Sql: " "}}
		}, invalidKind, "tiles[4].source.inline.sql"},
		{"mongo script", func(d *queravuev1.Dashboard) { setSavedPath(d, "q/find.mongo.js") }, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE, "tiles[0].source.saved_query.path"},
		{"not sql", func(d *queravuev1.Dashboard) { setSavedPath(d, "q/a.txt") }, invalidKind, "tiles[0].source.saved_query.path"},
		{"absolute path", func(d *queravuev1.Dashboard) { setSavedPath(d, "/etc/q.sql") }, invalidKind, "tiles[0].source.saved_query.path"},
		{"escaping path", func(d *queravuev1.Dashboard) { setSavedPath(d, "../q.sql") }, invalidKind, "tiles[0].source.saved_query.path"},
		{"unclean path", func(d *queravuev1.Dashboard) { setSavedPath(d, "a/../../q.sql") }, invalidKind, "tiles[0].source.saved_query.path"},
		{"windows path", func(d *queravuev1.Dashboard) { setSavedPath(d, `C:\q.sql`) }, invalidKind, "tiles[0].source.saved_query.path"},
		{"root id path", func(d *queravuev1.Dashboard) { setSavedPath(d, "default:q.sql") }, invalidKind, "tiles[0].source.saved_query.path"},
	}
	for _, tt := range tests {
		t.Run(tt.name, func(t *testing.T) {
			d := fullDashboard()
			tt.mutate(d)
			_, err := Encode(d, nil)
			wantKind(t, err, tt.kind)
			if !strings.Contains(err.Message, tt.field) {
				t.Errorf("message %q does not name %s", err.Message, tt.field)
			}
		})
	}
}

func setSavedPath(d *queravuev1.Dashboard, p string) {
	d.Tiles[0].Source.Query = &queravuev1.TileSource_SavedQuery{SavedQuery: &queravuev1.SavedQueryRef{Path: p}}
}

func TestTileAndFileLimits(t *testing.T) {
	d := &queravuev1.Dashboard{FormatVersion: 1, Title: "many"}
	for i := range MaxTiles {
		d.Tiles = append(d.Tiles, tile(fmt.Sprint("t", i), 0, 0, lineChart()))
	}
	data := mustEncode(t, d, nil)
	mustDecode(t, data)

	d.Tiles = append(d.Tiles, tile("one-too-many", 0, 0, lineChart()))
	_, err := Encode(d, nil)
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID)

	big := &queravuev1.Dashboard{FormatVersion: 1}
	for i := range 5 {
		tl := tile(fmt.Sprint("big", i), 0, 0, lineChart())
		tl.Title = strings.Repeat("a", maxStringBytes-1)
		big.Tiles = append(big.Tiles, tl)
	}
	_, err = Encode(big, nil)
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_TOO_LARGE)
	_, err = Decode(bytes.Repeat([]byte(" "), MaxFileBytes+1))
	wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_TOO_LARGE)
}

func TestDecodeRefusesHostileFiles(t *testing.T) {
	deep := strings.Repeat(`{"a":`, 100) + "1" + strings.Repeat("}", 100)
	tests := map[string]string{
		"deep nesting":        `{"format_version":1,"x":` + deep + `}`,
		"huge number":         `{"format_version":` + strings.Repeat("9", 400) + `}`,
		"huge float":          `{"format_version":1,"tiles":[{"id":"a","chart":{"kpi":{"thresholds":[{"at_least":1e999}]}}}]}`,
		"huge string":         `{"format_version":1,"title":"` + strings.Repeat("a", maxStringBytes+1) + `"}`,
		"duplicate key":       `{"format_version":1,"title":"a","title":"b"}`,
		"trailing data":       `{"format_version":1} {}`,
		"truncated":           `{"format_version":1,"tiles":[`,
		"not an object":       `[1]`,
		"wrong type":          `{"format_version":1,"title":5}`,
		"negative number":     `{"format_version":-1}`,
		"two chart types":     `{"format_version":1,"tiles":[{"id":"a","chart":{"line":{},"pie":{}}}]}`,
		"unknown enum":        `{"format_version":1,"tiles":[{"id":"a","chart":{"bar":{"mode":"diagonal"}}}]}`,
		"both sources":        `{"format_version":1,"tiles":[{"id":"a","source":{"saved_query":{"path":"a.sql"},"inline":{"sql":"select 1"}}}]}`,
		"missing version":     `{"title":"x"}`,
		"too many values":     `{"format_version":1,"x":[` + strings.Repeat("1,", maxNodes) + `1]}`,
		"too many tile nodes": `{"format_version":1,"tiles":[` + strings.Repeat("{},", MaxTiles) + `{}]}`,
	}
	for name, body := range tests {
		if got, err := Decode([]byte(body)); err == nil {
			t.Errorf("%s: accepted %v", name, got.Dashboard)
		}
	}
}

func FuzzDecode(f *testing.F) {
	seeds, _ := filepath.Glob(filepath.Join("testdata", "*.qvdash.json"))
	for _, path := range seeds {
		data, err := os.ReadFile(path)
		if err != nil {
			f.Fatal(err)
		}
		f.Add(data)
	}
	f.Fuzz(func(t *testing.T, data []byte) {
		decoded, err := Decode(data)
		if err != nil || decoded.ReadOnly {
			return
		}
		first, err := Encode(decoded.Dashboard, data)
		if err != nil {
			t.Fatalf("a decoded dashboard did not encode: %v", err)
		}
		again, err := Decode(first)
		if err != nil {
			t.Fatalf("encoder output did not decode: %v", err)
		}
		second, err := Encode(again.Dashboard, first)
		if err != nil || !bytes.Equal(first, second) {
			t.Fatalf("encode is not stable: %v\n%s\n%s", err, first, second)
		}
	})
}

func TestEncodeRefusesWhatDecodeWouldRefuse(t *testing.T) {
	kpi := func(thresholds ...*queravuev1.KpiThreshold) *queravuev1.Dashboard {
		d := fullDashboard()
		d.Tiles[3].Chart = &queravuev1.ChartSpec{Kind: &queravuev1.ChartSpec_Kpi{Kpi: &queravuev1.KpiChart{ValueColumn: "n", Thresholds: thresholds}}}
		return d
	}
	for name, d := range map[string]*queravuev1.Dashboard{
		"NaN":              kpi(&queravuev1.KpiThreshold{AtLeast: math.NaN()}),
		"infinity":         kpi(&queravuev1.KpiThreshold{AtLeast: math.Inf(-1)}),
		"many thresholds":  kpi(make([]*queravuev1.KpiThreshold, MaxThresholds+1)...),
		"long description": {FormatVersion: 1, Description: strings.Repeat("a", maxStringBytes+1)},
	} {
		_, err := Encode(d, nil)
		wantKind(t, err, queravuev1.DashboardErrorKind_DASHBOARD_ERROR_KIND_INVALID)
		_ = name
	}
}

func TestNewerThanKnown(t *testing.T) {
	for version, want := range map[string]bool{"1": false, "2": true, "99999999999999999999999": true, "-100000000": false, "1.00000000": false, "0": false} {
		if got := newerThanKnown(version); got != want {
			t.Errorf("newerThanKnown(%q) = %v, want %v", version, got, want)
		}
	}
}
