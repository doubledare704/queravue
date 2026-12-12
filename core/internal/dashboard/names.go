package dashboard

import queravuev1 "github.com/doubledare704/queravue/core/internal/gen/queravue/v1"

// MaxThresholds bounds the thresholds of one KPI tile.
const MaxThresholds = 16

var chartKinds = []string{"line", "bar", "pie", "kpi", "table"}

var orientationNames = map[string]queravuev1.BarOrientation{
	"vertical":   queravuev1.BarOrientation_BAR_ORIENTATION_VERTICAL,
	"horizontal": queravuev1.BarOrientation_BAR_ORIENTATION_HORIZONTAL,
}

var barModeNames = map[string]queravuev1.BarMode{
	"grouped": queravuev1.BarMode_BAR_MODE_GROUPED,
	"stacked": queravuev1.BarMode_BAR_MODE_STACKED,
}

var toneNames = map[string]queravuev1.ThresholdTone{
	"neutral":  queravuev1.ThresholdTone_THRESHOLD_TONE_UNSPECIFIED,
	"positive": queravuev1.ThresholdTone_THRESHOLD_TONE_POSITIVE,
	"warning":  queravuev1.ThresholdTone_THRESHOLD_TONE_WARNING,
	"critical": queravuev1.ThresholdTone_THRESHOLD_TONE_CRITICAL,
}
