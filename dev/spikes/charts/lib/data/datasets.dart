import 'dart:math' as math;

const kPoints = 5000;
const kSeries = 2;

class XYSeries {
  XYSeries(this.name, this.ys);
  final String name;
  final List<double> ys;
}

class XYData {
  XYData(this.xs, this.series);
  final List<double> xs;
  final List<XYSeries> series;

  int get length => xs.length;
}

final _start = DateTime.utc(2026, 12, 12, 9).millisecondsSinceEpoch.toDouble();

XYData timeSeries({int points = kPoints, int series = kSeries, int seed = 17}) {
  final rnd = math.Random(seed);
  final xs = List<double>.generate(points, (i) => _start + i * 5000.0);
  return XYData(xs, [
    for (var s = 0; s < series; s++)
      XYSeries('series ${s + 1}', _walk(rnd, points, 40.0 + s * 25)),
  ]);
}

class BarData {
  BarData(this.categories, this.series);
  final List<String> categories;
  final List<XYSeries> series;

  int get length => categories.length;
}

BarData categoryBars({int bars = kPoints, int series = kSeries, int seed = 17}) {
  final rnd = math.Random(seed);
  final perSeries = bars ~/ series;
  return BarData(
    [for (var i = 0; i < perSeries; i++) 'c$i'],
    [
      for (var s = 0; s < series; s++)
        XYSeries('series ${s + 1}', [for (var i = 0; i < perSeries; i++) 5 + rnd.nextDouble() * 95]),
    ],
  );
}

List<double> _walk(math.Random rnd, int n, double base) {
  final out = List<double>.filled(n, 0);
  var v = base;
  for (var i = 0; i < n; i++) {
    v = (v + (rnd.nextDouble() - 0.5) * 4).clamp(0, 200).toDouble();
    out[i] = v;
  }
  return out;
}
