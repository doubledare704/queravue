import 'dart:math' as math;

import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;

import 'chart_format.dart';
import 'chart_values.dart';

export 'chart_values.dart' show ChartColumnError, ChartMappingError;

typedef ChartPoint = ({double x, double? y});

class ChartSeries {
  ChartSeries(this.name);
  final String name;
  final points = <ChartPoint>[];

  String get summary {
    double? low, high;
    for (final p in points) {
      final v = p.y;
      if (v == null) continue;
      low = math.min(low ?? v, v);
      high = math.max(high ?? v, v);
    }
    String show(double? v) => v == null ? 'no value' : ChartFormat.number(v);
    return '$name latest ${show(points.lastOrNull?.y)}, min ${show(low)}, max ${show(high)}';
  }
}

class ChartSeriesData {
  ChartSeriesData(
    this.series,
    this.categories,
    this.time,
    this.bar,
    this.horizontal,
    this.stacked,
    this.area,
    this.rows,
    this.truncated,
  );
  final List<ChartSeries> series;
  final List<String> categories;
  final bool time, bar, horizontal, stacked, area, truncated;
  final int rows;
  late final summary =
      '${series.map((s) => s.summary).join('. ')}. $rows rows${truncated ? ', truncated' : ''}';

  factory ChartSeriesData.line(pb.ChartData data, pb.LineChart spec) => _build(
    data,
    spec.xColumn,
    spec.yColumns,
    spec.seriesColumn,
    area: spec.area,
  );
  factory ChartSeriesData.bar(pb.ChartData data, pb.BarChart spec) => _build(
    data,
    spec.categoryColumn,
    spec.valueColumns,
    spec.seriesColumn,
    bar: spec,
  );

  static ChartSeriesData _build(
    pb.ChartData data,
    String x,
    List<String> ys,
    String split, {
    bool area = false,
    pb.BarChart? bar,
  }) {
    final xi = resolveChartColumn(data, x);
    final values = ys.toSet().toList();
    if (values.isEmpty) {
      throw const ChartMappingError('Select at least one value column.');
    }
    final yi = [for (final v in values) resolveChartColumn(data, v)];
    final si = split.isEmpty ? null : resolveChartColumn(data, split);
    final groups = <(String, int), ChartSeries>{};
    final categories = <(String, int), int>{};
    final occurrences = <(String, String), int>{};
    bool? time;
    for (final row in data.rows) {
      final axis = chartCellAt(row, xi);
      final key = si == null ? '' : chartLabel(chartCellAt(row, si));
      final double coordinate;
      if (bar != null) {
        final label = chartLabel(axis);
        final occurrence = occurrences.update(
          (label, key),
          (v) => v + 1,
          ifAbsent: () => 0,
        );
        coordinate = categories.putIfAbsent((
          label,
          occurrence,
        ), () => categories.length).toDouble();
      } else {
        if (isChartNull(axis)) continue;
        final number = chartNumber(axis);
        final date = axis!.hasTimestampValue()
            ? axis.timestampValue.toDateTime()
            : number == null && axis.hasTextValue()
            ? DateTime.tryParse(axis.textValue.trim())
            : null;
        time ??= date != null;
        if (time != (date != null) || (number == null && date == null)) {
          throw ChartMappingError(
            'Column "$x" must contain numbers or dates of a consistent type.',
          );
        }
        coordinate = number ?? date!.millisecondsSinceEpoch.toDouble();
      }
      for (final (i, index) in yi.indexed) {
        final series = groups.putIfAbsent(
          (key, i),
          () => ChartSeries(
            si == null
                ? values[i]
                : values.length == 1
                ? key
                : '$key · ${values[i]}',
          ),
        );
        series.points.add((
          x: coordinate,
          y: chartNumber(chartCellAt(row, index)),
        ));
      }
    }
    for (final s in groups.values) {
      if (!s.points.indexed.any(
        (p) => p.$1 > 0 && p.$2.x < s.points[p.$1 - 1].x,
      )) {
        continue;
      }
      final ordered = s.points.indexed.toList()
        ..sort((a, b) {
          final order = a.$2.x.compareTo(b.$2.x);
          return order == 0 ? a.$1.compareTo(b.$1) : order;
        });
      s.points.setAll(0, ordered.map((p) => p.$2));
    }
    return ChartSeriesData(
      groups.values.toList(),
      categories.keys.map((k) => k.$1).toList(),
      time ?? false,
      bar != null,
      bar?.orientation == pb.BarOrientation.BAR_ORIENTATION_HORIZONTAL,
      bar?.mode == pb.BarMode.BAR_MODE_STACKED,
      area,
      data.rows.length,
      data.truncated,
    );
  }
}
