import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/dashboard/presentation/charts/axis_ticks.dart';
import 'package:queravue/features/dashboard/presentation/charts/chart_format.dart';
import 'package:queravue/features/dashboard/presentation/charts/chart_scale.dart';
import 'package:queravue/features/dashboard/presentation/charts/label_cache.dart';
import 'package:queravue/features/dashboard/presentation/charts/lttb.dart';

void main() {
  test('largest triangles preserve endpoints and the isolated peak', () {
    for (final (ys, n, want) in <(List<double>, int, List<int>)>[
      ([], 3, []),
      ([1], 3, [0]),
      ([1, 2, 3], 3, [0, 1, 2]),
      ([1, 2, 3], 2, [0, 1, 2]),
      ([0, 0, 9, 0, 0], 3, [0, 2, 4]),
      ([1, 1, 1, 1, 1, 1], 4, [0, 1, 3, 5]),
    ]) {
      expect(
        lttbIndices(List.generate(ys.length, (i) => i.toDouble()), ys, n),
        want,
      );
    }
    expect(() => lttbIndices([], [0], 3), throwsArgumentError);
  });
  test('linear, reversed, collapsed, time and band scales', () {
    for (final (scale, input, pixel) in <(ChartScale, double, double)>[
      (const ChartScale.linear(-1, 1, 10, 0), 0, 5),
      (const ChartScale.linear(7, 7, 10, 20), 7, 15),
      (ChartScale.band(4, 0, 80), 2, 50),
      (
        ChartScale.time(DateTime.utc(1970), DateTime.utc(1970, 1, 1, 1), 0, 60),
        1800000,
        30,
      ),
    ]) {
      expect(scale.map(input), pixel);
      expect(scale.invert(pixel), input);
    }
    expect(ChartScale.band(4, 0, 80).bandwidth, 20);
  });
  test('nice ticks stay bounded and inside the domain', () {
    for (final (a, b, count, want) in <(double, double, int, List<double>)>[
      (-3, 7, 5, [-2, 0, 2, 4, 6]),
      (1, 1, 5, [1]),
      (0, .5, 2, [0, .5]),
      (0, 100, 0, [0, 100]),
    ]) {
      expect(AxisTicks.linear(a, b, count), want);
    }
    expect(AxisTicks.linear(1e16, 1e16 + 2, 9).length, lessThan(12));
  });
  test('midnight follows the offset at the tick across both DST edges', () {
    const h = 3600000.0;
    for (final (before, after, expected) in <(int, int, List<double>)>[
      (-5, -4, [5, 28, 52]),
      (-4, -5, [4, 29, 53]),
      (14, 14, [10, 34, 58]),
      (-12, -12, [12, 36, 60]),
    ]) {
      expect(
        AxisTicks.time(
          0,
          63 * h,
          3,
          offsetAt: (ms) => Duration(hours: ms < 12 * h ? before : after),
        ),
        expected.map((v) => v * h),
      );
    }
  });
  test('hourly ticks include both occurrences of a repeated hour and skip the nonexistent one', () {
    const h = 3600000.0;
    for (final change in [-1, 1]) {
      expect(
        AxisTicks.time(
          0,
          4 * h,
          4,
          offsetAt: (ms) => Duration(hours: ms < 2 * h ? 0 : change),
        ),
        [0, h, 2 * h, 3 * h, 4 * h],
      );
    }
    expect(
      AxisTicks.time(-h, h, 2, offsetAt: (_) => const Duration(minutes: 345)),
      [-.75 * h, .25 * h],
    );
  });
  test('units, grouping, SI, durations and local time', () {
    for (final (v, compact, unit, want) in <(double, bool, String, String)>[
      (-1234567.25, false, 'ms', '-1,234,567.25 ms'),
      (1500, true, 'B', '1.5k B'),
      (999949, true, '', '999.9k'),
      (999950, true, '', '1M'),
      (999999999, true, '', '1G'),
      (-999950, true, 'B', '-1M B'),
      (1e6, true, '', '1M'),
      (-2e9, true, '', '-2G'),
      (double.nan, false, '', '—'),
      (.001, false, '', '0.001'),
    ]) {
      expect(ChartFormat.number(v, compact: compact, unit: unit), want);
    }
    for (final (v, want) in <(double, String)>[
      (88.86229387864073, '88.86'),
      (1234567.891, '1,234,567.89'),
      (0.000123456, '0.000123'),
      (42, '42'),
    ]) {
      expect(ChartFormat.reading(v), want);
    }
    expect(
      ChartFormat.duration(const Duration(hours: -26, milliseconds: -10)),
      '-26:00:00.010',
    );
    final local = DateTime(2026, 1, 2, 3, 4, 5);
    expect(
      ChartFormat.time(local.millisecondsSinceEpoch.toDouble()),
      '2026-01-02 03:04:05 ${local.timeZoneName}',
    );
  });
  testWidgets('cache reuses layouts and evicts at 256', (tester) async {
    final cache = LabelCache();
    addTearDown(cache.dispose);
    TextPainter label(int i) => cache.layout('$i', const TextStyle(), 100);
    expect(label(0), same(label(0)));
    for (var i = 1; i < 500; i++) {
      label(i);
    }
    expect(cache.length, 256);
  });
}
