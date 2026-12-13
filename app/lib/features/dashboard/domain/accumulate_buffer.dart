import 'dart:collection';

import 'package:fixnum/fixnum.dart';
import 'package:flutter/foundation.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;

import '../../../core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/query.pb.dart' as q;
import 'dashboard_models.dart';

@immutable
class AccumulateSample {
  const AccumulateSample({
    required this.executedAt,
    required this.row,
    this.elapsedMs = 0,
  });

  final DateTime executedAt;
  final q.Row row;
  final int elapsedMs;
}

class AccumulateBuffer {
  AccumulateBuffer({int maxPoints = DashboardLimits.defaultAccumulatePoints})
    : _capacity = normalizeMaxPoints(maxPoints);

  static const String defaultTimestampColumn = 'executed_at';

  final ListQueue<AccumulateSample> _samples = ListQueue<AccumulateSample>();
  List<q.Column> _columns = const [];
  int _capacity;

  static int normalizeMaxPoints(int maxPoints) => maxPoints <= 0
      ? DashboardLimits.defaultAccumulatePoints
      : maxPoints.clamp(1, DashboardLimits.maxAccumulatePoints);

  int get capacity => _capacity;
  int get length => _samples.length;
  bool get isEmpty => _samples.isEmpty;
  bool get isNotEmpty => _samples.isNotEmpty;
  List<AccumulateSample> get samples =>
      List<AccumulateSample>.unmodifiable(_samples);
  List<q.Column> get columns => List<q.Column>.unmodifiable(_columns);

  void resize(int maxPoints) {
    _capacity = normalizeMaxPoints(maxPoints);
    while (_samples.length > _capacity) {
      _samples.removeFirst();
    }
  }

  void clear() {
    _columns = const [];
    _samples.clear();
  }

  bool append(pb.ChartData data, {DateTime? fallbackTime}) {
    if (data.rows.isEmpty) return false;
    if (data.rows.length > 1) {
      throw DashboardFailure(
        DashboardErrorKind.invalid,
        'Accumulate needs a one-row query; this one returned '
        '${data.rows.length} rows.',
        hint: 'Aggregate the query to one row, or turn accumulate off.',
      );
    }

    if (_columns.isNotEmpty && !_columnsMatch(_columns, data.columns)) {
      _samples.clear();
    }
    _columns = List<q.Column>.unmodifiable(data.columns);

    final executedAt = data.hasExecutedAt()
        ? data.executedAt.toDateTime().toUtc()
        : (fallbackTime ?? DateTime.now().toUtc());

    while (_samples.length >= _capacity) {
      _samples.removeFirst();
    }
    _samples.addLast(
      AccumulateSample(
        executedAt: executedAt,
        row: data.rows.first,
        elapsedMs: data.elapsedMs,
      ),
    );
    return true;
  }

  pb.ChartData toChartData({
    String timestampColumnName = defaultTimestampColumn,
  }) {
    if (_samples.isEmpty) return pb.ChartData()..freeze();

    final includeTimestamp =
        timestampColumnName.isNotEmpty &&
        !_columns.any((c) => c.name == timestampColumnName);

    final outColumns = <q.Column>[
      if (includeTimestamp)
        q.Column(
          name: timestampColumnName,
          typeName: 'timestamptz',
          kind: q.ValueKind.VALUE_KIND_TIMESTAMPTZ,
        ),
      ..._columns,
    ];

    final outRows = <q.Row>[
      for (final sample in _samples)
        q.Row(
          values: [
            if (includeTimestamp)
              q.Value(
                timestampValue: ts.Timestamp.fromDateTime(
                  sample.executedAt.toUtc(),
                ),
              ),
            ...sample.row.values,
          ],
        ),
    ];

    final latest = _samples.last;
    return pb.ChartData(
      columns: outColumns,
      rows: outRows,
      truncated: false,
      rowCountSeen: Int64(_samples.length),
      elapsedMs: latest.elapsedMs,
      executedAt: ts.Timestamp.fromDateTime(latest.executedAt.toUtc()),
    )..freeze();
  }

  List<double?> sparklineFor(String valueColumn) {
    final index = _uniqueColumnIndex(valueColumn);
    if (index == null || _samples.isEmpty) return const [];
    return List<double?>.unmodifiable([
      for (final sample in _samples) _cellNumber(sample.row, index),
    ]);
  }

  double? previousValueFor(String valueColumn) {
    if (_samples.length < 2) return null;
    final index = _uniqueColumnIndex(valueColumn);
    if (index == null) return null;
    return _cellNumber(_samples.elementAt(_samples.length - 2).row, index);
  }

  double? latestValueFor(String valueColumn) {
    if (_samples.isEmpty) return null;
    final index = _uniqueColumnIndex(valueColumn);
    if (index == null) return null;
    return _cellNumber(_samples.last.row, index);
  }

  int? _uniqueColumnIndex(String name) {
    if (name.isEmpty) return null;
    int? found;
    for (var i = 0; i < _columns.length; i++) {
      if (_columns[i].name == name) {
        if (found != null) return null;
        found = i;
      }
    }
    return found;
  }
}

bool _columnsMatch(List<q.Column> a, List<q.Column> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i].name != b[i].name || a[i].kind != b[i].kind) return false;
  }
  return true;
}

double? _cellNumber(q.Row row, int index) {
  if (index < 0 || index >= row.values.length) return null;
  final v = row.values[index];
  if (v.hasNullValue() || v.whichKind() == q.Value_Kind.notSet) return null;
  final value = switch (v.whichKind()) {
    q.Value_Kind.intValue => v.intValue.toDouble(),
    q.Value_Kind.doubleValue => v.doubleValue,
    q.Value_Kind.decimalValue => double.tryParse(v.decimalValue),
    q.Value_Kind.textValue => double.tryParse(v.textValue),
    _ => null,
  };
  return value != null && value.isFinite ? value : null;
}
