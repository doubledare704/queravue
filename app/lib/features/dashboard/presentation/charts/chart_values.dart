import 'dart:math' as math;

import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;

import 'chart_format.dart';

const int _maxCellPreviewChars = 200;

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

int resolveChartColumn(pb.ChartData data, String label) {
  final indices = [
    for (final (i, c) in data.columns.indexed)
      if (c.name == label) i,
  ];
  if (indices.length != 1) throw ChartColumnError(label, indices.length);
  return indices.single;
}

q.Value? chartCellAt(q.Row row, int index) =>
    index >= 0 && index < row.values.length ? row.values[index] : null;

bool isChartNull(q.Value? v) =>
    v == null || v.hasNullValue() || v.whichKind() == q.Value_Kind.notSet;

bool isNumericValueKind(q.ValueKind kind) =>
    kind == q.ValueKind.VALUE_KIND_INT ||
    kind == q.ValueKind.VALUE_KIND_FLOAT ||
    kind == q.ValueKind.VALUE_KIND_DECIMAL;

double? chartNumber(q.Value? v) {
  final value = switch (v?.whichKind()) {
    q.Value_Kind.intValue => v!.intValue.toDouble(),
    q.Value_Kind.doubleValue => v!.doubleValue,
    q.Value_Kind.decimalValue => double.tryParse(v!.decimalValue),
    q.Value_Kind.textValue => double.tryParse(v!.textValue),
    _ => null,
  };
  return value != null && value.isFinite ? value : null;
}

String chartLabel(q.Value? v) => chartCellDisplay(v).text;

({String text, bool isNull}) chartCellDisplay(q.Value? v) {
  if (isChartNull(v)) return (text: 'NULL', isNull: true);
  final raw = _formatProtoValue(v!);
  return (text: _boundedPreview(raw), isNull: false);
}

String _formatProtoValue(q.Value v) => switch (v.whichKind()) {
  q.Value_Kind.boolValue => v.boolValue.toString(),
  q.Value_Kind.intValue => v.intValue.toString(),
  q.Value_Kind.doubleValue =>
    v.doubleValue.isNaN
        ? 'NaN'
        : v.doubleValue.isInfinite
        ? (v.doubleValue.isNegative ? '-Infinity' : 'Infinity')
        : ChartFormat.number(v.doubleValue),
  q.Value_Kind.decimalValue => v.decimalValue,
  q.Value_Kind.textValue => v.textValue,
  q.Value_Kind.uuidValue => v.uuidValue,
  q.Value_Kind.jsonValue => v.jsonValue,
  q.Value_Kind.timestampValue => ChartFormat.time(
    v.timestampValue.toDateTime().millisecondsSinceEpoch.toDouble(),
  ),
  q.Value_Kind.bytesValue => _formatBytes(v.bytesValue),
  q.Value_Kind.arrayValue => _formatArray(v.arrayValue.values),
  q.Value_Kind.nullValue || q.Value_Kind.notSet => 'NULL',
};

String _formatBytes(List<int> bytes) {
  final limit = math.min(bytes.length, 99);
  final sb = StringBuffer(r'\x');
  for (var i = 0; i < limit; i++) {
    sb.write(bytes[i].toRadixString(16).padLeft(2, '0'));
  }
  if (bytes.length > limit) sb.write('…');
  return sb.toString();
}

String _formatArray(List<q.Value> values) {
  final sb = StringBuffer('[');
  for (var i = 0; i < values.length; i++) {
    if (i > 0) sb.write(', ');
    if (sb.length > _maxCellPreviewChars) {
      sb.write('…');
      break;
    }
    sb.write(
      isChartNull(values[i]) ? 'NULL' : _formatProtoValue(values[i]),
    );
  }
  sb.write(']');
  return sb.toString();
}

String _boundedPreview(String s) {
  var text = s;
  if (text.length > _maxCellPreviewChars) {
    var end = _maxCellPreviewChars;
    if (text.codeUnitAt(end - 1) & 0xFC00 == 0xD800) end--;
    text = '${text.substring(0, end)}…';
  }
  return text.replaceAll(RegExp(r'[\r\n\t]+'), ' ');
}
