import 'dart:math' as math;

class LinearScale {
  LinearScale(this.d0, this.d1, this.r0, this.r1);
  final double d0, d1, r0, r1;

  double map(double v) => d1 == d0 ? (r0 + r1) / 2 : r0 + (v - d0) / (d1 - d0) * (r1 - r0);
  double invert(double px) => r1 == r0 ? d0 : d0 + (px - r0) / (r1 - r0) * (d1 - d0);
}

List<double> niceTicks(double min, double max, int target) {
  if (!(max > min)) return [min];
  final step = _niceStep((max - min) / math.max(1, target));
  final first = (min / step).ceil() * step;
  return [for (var v = first; v <= max + step * 1e-9; v += step) v];
}

double _niceStep(double raw) {
  final exp = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
  final f = raw / exp;
  final nice = f <= 1 ? 1 : f <= 2 ? 2 : f <= 5 ? 5 : 10;
  return nice * exp;
}

const _timeSteps = <double>[
  1e3, 5e3, 15e3, 30e3, 60e3, 300e3, 900e3, 1800e3, 3600e3, 3 * 3600e3, 6 * 3600e3, 12 * 3600e3, 86400e3,
];

List<double> timeTicks(double minMs, double maxMs, int target) {
  if (!(maxMs > minMs)) return [minMs];
  final raw = (maxMs - minMs) / math.max(1, target);
  final step = _timeSteps.firstWhere((s) => s >= raw, orElse: () => _timeSteps.last);
  final offset = DateTime.now().timeZoneOffset.inMilliseconds.toDouble();
  final first = ((minMs + offset) / step).ceil() * step - offset;
  return [for (var v = first; v <= maxMs; v += step) v];
}

String formatTime(double ms) {
  final t = DateTime.fromMillisecondsSinceEpoch(ms.round());
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}';
}

String formatNumber(double v) {
  final a = v.abs();
  if (a >= 1e6) return '${(v / 1e6).toStringAsFixed(1)}M';
  if (a >= 1e3) return '${(v / 1e3).toStringAsFixed(1)}k';
  return a >= 100 || v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}

int nearestIndex(List<double> sorted, double x) {
  var lo = 0, hi = sorted.length - 1;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (sorted[mid] < x) {
      lo = mid + 1;
    } else {
      hi = mid;
    }
  }
  if (lo > 0 && (x - sorted[lo - 1]).abs() <= (sorted[lo] - x).abs()) return lo - 1;
  return lo;
}
