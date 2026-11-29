package monitorutil

import "github.com/doubledare704/queravue/core/internal/engine"

// ApplicationName identifies dedicated connections in server activity lists.
const ApplicationName = "queravue-monitor"

// Gauge describes a value the server reports directly.
func Gauge(key, label string, unit engine.MetricUnit, group engine.MetricGroup) engine.MetricDescriptor {
	return engine.MetricDescriptor{Key: key, Label: label, Unit: unit, Group: group, Kind: engine.MetricGauge}
}

// Counter describes a cumulative value converted to a per-second rate by the sampler.
func Counter(key, label string, group engine.MetricGroup) engine.MetricDescriptor {
	return engine.MetricDescriptor{Key: key, Label: label, Unit: engine.MetricPerSecond, Group: group, Kind: engine.MetricCounter}
}

// Put leaves the key absent when the server did not report a value.
func Put(values map[string]float64, key string, value *float64) {
	if value != nil {
		values[key] = *value
	}
}

// PutHitRatio leaves the ratio absent until at least one lookup has occurred.
func PutHitRatio(values map[string]float64, hits, misses *float64) {
	if hits != nil && misses != nil && *hits+*misses > 0 {
		values[engine.MetricCacheHitRatio] = *hits / (*hits + *misses)
	}
}
