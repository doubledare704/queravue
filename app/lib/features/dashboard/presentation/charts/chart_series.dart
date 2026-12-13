import 'dart:math' as math;

import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;

import 'chart_format.dart';

class ChartMappingError implements Exception {
  const ChartMappingError(this.message);
  final String message;
  @override
  String toString() => message;
}

class ChartColumnError extends ChartMappingError {
  ChartColumnError(this.label, this.count)
    : super(
        count == 0
            ? 'Column "$label" is missing from the result.'
            : '"$label" appears $count times in the result. Give each column a distinct alias.',
      );
  final String label;
  final int count;
}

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
    int resolve(String label) {
      final indices = [
        for (final (i, c) in data.columns.indexed)
          if (c.name == label) i,
      ];
      if (indices.length != 1) throw ChartColumnError(label, indices.length);
      return indices.single;
    }

    final xi = resolve(x);
    final values = ys.toSet().toList();
    if (values.isEmpty) {
      throw const ChartMappingError('Select at least one value column.');
    }
    final yi = values.map(resolve).toList();
    final si = split.isEmpty ? null : resolve(split);
    final groups = <(String, int), ChartSeries>{};
    final categories = <(String, int), int>{};
    final occurrences = <(String, String), int>{};
    bool? time;
    for (final row in data.rows) {
      q.Value? cell(int i) => i < row.values.length ? row.values[i] : null;
      final axis = cell(xi);
      final key = si == null ? '' : _label(cell(si));
      final double coordinate;
      if (bar != null) {
        final label = _label(axis);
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
        if (axis == null ||
            axis.hasNullValue() ||
            axis.whichKind() == q.Value_Kind.notSet) {
          continue;
        }
        final number = _number(axis);
        final date = axis.hasTimestampValue()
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
        series.points.add((x: coordinate, y: _number(cell(index))));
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

double? _number(q.Value? v) {
  final value = switch (v?.whichKind()) {
    q.Value_Kind.intValue => v!.intValue.toDouble(),
    q.Value_Kind.doubleValue => v!.doubleValue,
    q.Value_Kind.decimalValue => double.tryParse(v!.decimalValue),
    q.Value_Kind.textValue => double.tryParse(v!.textValue),
    _ => null,
  };
  return value != null && value.isFinite ? value : null;
}

String _label(q.Value? v) => switch (v?.whichKind()) {
  q.Value_Kind.textValue => v!.textValue,
  q.Value_Kind.uuidValue => v!.uuidValue,
  q.Value_Kind.jsonValue => v!.jsonValue,
  q.Value_Kind.boolValue => v!.boolValue.toString(),
  q.Value_Kind.intValue => v!.intValue.toString(),
  q.Value_Kind.decimalValue => v!.decimalValue,
  q.Value_Kind.doubleValue => ChartFormat.number(v!.doubleValue),
  q.Value_Kind.timestampValue => ChartFormat.time(
    v!.timestampValue.toDateTime().millisecondsSinceEpoch.toDouble(),
  ),
  _ => 'NULL',
};
