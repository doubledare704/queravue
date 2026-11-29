package monitor

import (
	"time"

	"github.com/doubledare704/queravue/core/internal/engine"
)

type history struct {
	samples []engine.MetricSample
	start   int
}

func (h *history) append(sample engine.MetricSample) {
	if len(h.samples) < historyCapacity {
		h.samples = append(h.samples, sample)
		return
	}
	h.samples[h.start] = sample
	h.start = (h.start + 1) % historyCapacity
}

func (h *history) snapshot(now time.Time) []engine.MetricSample {
	cutoff := now.Add(-historyWindow)
	var result []engine.MetricSample
	for offset := range h.samples {
		sample := h.samples[(h.start+offset)%len(h.samples)]
		if !sample.At.Before(cutoff) {
			result = append(result, sample)
		}
	}
	return result
}
