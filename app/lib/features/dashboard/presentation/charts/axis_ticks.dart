import 'dart:math' as math;

abstract final class AxisTicks {
  static List<double> linear(double min, double max, int target) {
    if (max <= min) return [min];
    final raw = (max - min) / target.clamp(1, 100);
    if (!raw.isFinite || raw == 0) return [min, max];
    final base = math.pow(10, (math.log(raw) / math.ln10).floor()).toDouble();
    if (base == 0) return [min, max];
    final step =
        [1, 2, 5, 10].firstWhere((v) => v * base >= raw, orElse: () => 10) *
        base;
    if (!step.isFinite) return [min, max];
    final first = (min / step - 1e-10).ceilToDouble();
    final ticks = <double>{
      for (var i = 0; i <= 101 && first + i <= max / step + 1e-10; i++)
        ((first + i) * step).clamp(min, max).toDouble(),
    };
    return ticks.isEmpty ? [min, max] : ticks.toList();
  }

  static List<double> time(
    double min,
    double max,
    int target, {
    Duration Function(int)? offsetAt,
  }) {
    if (max <= min) return [min];
    const day = Duration.millisecondsPerDay;
    final raw = (max - min) / target.clamp(1, 100);
    final step =
        const [
          1,
          5,
          10,
          50,
          100,
          500,
          1000,
          5000,
          15000,
          30000,
          60000,
          300000,
          900000,
          1800000,
          3600000,
          10800000,
          21600000,
          43200000,
          day,
          7 * day,
          30 * day,
          90 * day,
          365 * day,
        ].firstWhere(
          (s) => s >= raw,
          orElse: () => (raw / (365 * day)).ceil() * 365 * day,
        );
    int offset(int ms) =>
        (offsetAt?.call(ms) ??
                DateTime.fromMillisecondsSinceEpoch(ms).timeZoneOffset)
            .inMilliseconds;
    final ticks = <double>[];
    var cursor = min.ceil();
    while (cursor <= max) {
      final shift = offset(cursor);
      final delta = (-(cursor + shift)) % step;
      if (delta == 0) ticks.add(cursor.toDouble());
      // Recheck the offset before accepting a boundary across a clock change.
      final next = cursor + (delta == 0 ? step : delta);
      final end = math.min(next, max.floor());
      if (offset(end) == shift) {
        cursor = next;
        continue;
      }
      var lo = cursor + 1, hi = end;
      while (lo < hi) {
        final mid = (lo + hi) >> 1;
        if (offset(mid) == shift) {
          lo = mid + 1;
        } else {
          hi = mid;
        }
      }
      cursor = lo;
    }
    return ticks.isEmpty ? [min] : ticks;
  }
}
