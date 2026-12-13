import 'dart:math' as math;
import 'dart:ui';

import 'axis_ticks.dart';
import 'chart_format.dart';
import 'chart_scale.dart';
import 'chart_series.dart';
import 'lttb.dart';

typedef Tick = (double, String);
typedef Reading = ({int series, double? value});

class SeriesPath {
  final path = Path();
  final fill = Path();
  final dots = <Offset>[];
}

class ChartGeometry {
  ChartGeometry(this.data, this.size)
    : plot = Rect.fromLTRB(
        data.horizontal ? (size.width * .36).clamp(60.0, 180.0) : 60,
        32,
        size.width - 20,
        size.height - 28,
      ) {
    if (plot.isEmpty || data.series.isEmpty) return;
    final positive = List<double>.filled(data.categories.length, 0);
    final negative = List<double>.filled(data.categories.length, 0);
    var low = data.bar || data.area ? 0.0 : double.infinity;
    var high = -low;
    for (final (i, s) in data.series.indexed) {
      for (final p in s.points) {
        (readings[p.x] ??= []).add((series: i, value: p.y));
        final v = p.y;
        if (v == null) continue;
        var end = v;
        if (data.stacked) {
          final totals = v < 0 ? negative : positive;
          end = totals[p.x.toInt()] += v;
        }
        low = math.min(low, end);
        high = math.max(high, end);
      }
    }
    xs.addAll(readings.keys);
    xs.sort();
    if (!low.isFinite || !high.isFinite) {
      low = 0;
      high = 1;
    }
    if (low == high) {
      final pad = low == 0 ? 1.0 : low.abs() * .1;
      low -= pad;
      high += pad;
    }
    final horizontal = data.horizontal;
    y = ChartScale.linear(
      low,
      high,
      horizontal ? plot.left : plot.bottom,
      horizontal ? plot.right : plot.top,
    );
    x = data.bar
        ? ChartScale.band(
            xs.length,
            horizontal ? plot.top : plot.left,
            horizontal ? plot.bottom : plot.right,
          )
        : data.time
        ? ChartScale.time(
            DateTime.fromMillisecondsSinceEpoch(xs.first.round()),
            DateTime.fromMillisecondsSinceEpoch(xs.last.round()),
            plot.left,
            plot.right,
          )
        : ChartScale.linear(xs.first, xs.last, plot.left, plot.right);
    final valueTicks = horizontal ? bottom : left;
    for (final t in AxisTicks.linear(
      low,
      high,
      horizontal ? plot.width ~/ 80 : math.min(6, plot.height ~/ 34),
    )) {
      valueTicks.add((y.map(t), ChartFormat.number(t, compact: true)));
    }
    if (data.bar) {
      final stride = math.max(1, ((horizontal ? 26 : 80) / x.bandwidth).ceil());
      for (var i = 0; i < xs.length; i += stride) {
        (horizontal ? left : bottom).add((x.map(xs[i]), data.categories[i]));
      }
      positive.fillRange(0, positive.length, 0);
      negative.fillRange(0, negative.length, 0);
      for (final (i, s) in data.series.indexed) {
        paths.add(_bars(s, i, positive, negative));
      }
    } else {
      final target = plot.width ~/ 120;
      final ticks = data.time
          ? AxisTicks.time(x.min, x.max, target)
          : AxisTicks.linear(x.min, x.max, target);
      final daily =
          (x.max - x.min) >= Duration.millisecondsPerDay * math.max(1, target);
      for (final t in ticks) {
        bottom.add((
          x.map(t),
          data.time
              ? ChartFormat.time(t, dateOnly: daily, clockOnly: !daily)
              : ChartFormat.number(t, compact: true),
        ));
      }
      paths.addAll(data.series.map(_line));
    }
  }
  final ChartSeriesData data;
  final Size size;
  final Rect plot;
  late final ChartScale x, y;
  final paths = <SeriesPath>[];
  final readings = <double, List<Reading>>{};
  final xs = <double>[];
  final bottom = <Tick>[], left = <Tick>[];

  double? nearest(Offset point) {
    if (xs.isEmpty ||
        point.dx < plot.left ||
        point.dx > plot.right ||
        point.dy < plot.top ||
        point.dy > plot.bottom) {
      return null;
    }
    final value = x.invert(data.horizontal ? point.dy : point.dx);
    var lo = 0, hi = xs.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (xs[mid] < value) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    if (lo > 0 && value - xs[lo - 1] <= xs[lo] - value) return xs[lo - 1];
    return xs[lo];
  }

  SeriesPath _bars(
    ChartSeries s,
    int index,
    List<double> positive,
    List<double> negative,
  ) {
    final result = SeriesPath();
    final inner = x.bandwidth * .8;
    final width = data.stacked ? inner : inner / data.series.length;
    for (final p in s.points) {
      final v = p.y;
      if (v == null) continue;
      final totals = v < 0 ? negative : positive;
      final i = p.x.toInt();
      final start = totals[i];
      if (data.stacked) totals[i] += v;
      final a = x.map(p.x) - inner / 2 + (data.stacked ? 0 : index * width);
      final b = a + width;
      final from = y.map(start), to = y.map(start + v);
      final lo = math.min(from, to), hi = math.max(from, to);
      result.path.addRect(
        data.horizontal
            ? Rect.fromLTRB(lo, a, hi, b)
            : Rect.fromLTRB(a, lo, b, hi),
      );
    }
    return result;
  }

  SeriesPath _line(ChartSeries series) {
    final result = SeriesPath();
    final limit = math.max(3, (plot.width * 2).floor());
    final points = series.points;
    var start = 0;
    while (start < points.length) {
      if (points[start].y == null) {
        start++;
        continue;
      }
      var end = start + 1;
      while (end < points.length && points[end].y != null) {
        end++;
      }
      final length = end - start;
      final threshold = math.max(3, (limit * length / points.length).ceil());
      final visible = points.length > limit && length > threshold
          ? lttbIndices(
              [for (var i = start; i < end; i++) points[i].x],
              [for (var i = start; i < end; i++) points[i].y!],
              threshold,
            )
          : null;
      final first = x.map(points[start].x);
      if (length == 1) {
        result.dots.add(Offset(first, y.map(points[start].y!)));
      } else {
        final segment = Path()..moveTo(first, y.map(points[start].y!));
        for (var j = 1; j < (visible?.length ?? length); j++) {
          final p = points[start + (visible?[j] ?? j)];
          segment.lineTo(x.map(p.x), y.map(p.y!));
        }
        result.path.addPath(segment, Offset.zero);
        if (data.area) {
          segment
            ..lineTo(x.map(points[end - 1].x), y.map(0))
            ..lineTo(first, y.map(0))
            ..close();
          result.fill.addPath(segment, Offset.zero);
        }
      }
      start = end;
    }
    return result;
  }
}
