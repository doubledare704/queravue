import 'package:flutter/foundation.dart';

import '../../../core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/query.pb.dart' as q;
import 'dashboard_models.dart';

@immutable
class ResultColumnInfo {
  const ResultColumnInfo({
    required this.index,
    required this.name,
    required this.typeName,
    required this.kind,
    required this.occurrenceCount,
  });

  final int index;
  final String name;
  final String typeName;
  final q.ValueKind kind;
  final int occurrenceCount;

  bool get isDuplicate => occurrenceCount > 1;
  bool get isMappable => name.isNotEmpty && occurrenceCount == 1;
  bool get isNumeric => isNumericValueKind(kind);
  bool get isTimestamp => kind == q.ValueKind.VALUE_KIND_TIMESTAMPTZ;
  bool get isText => kind == q.ValueKind.VALUE_KIND_TEXT;
}

@immutable
class ChartSuggestion {
  const ChartSuggestion({required this.spec, required this.reason});

  final TileChartSpec spec;
  final String reason;
}

bool isNumericValueKind(q.ValueKind kind) =>
    kind == q.ValueKind.VALUE_KIND_INT ||
    kind == q.ValueKind.VALUE_KIND_FLOAT ||
    kind == q.ValueKind.VALUE_KIND_DECIMAL;

Map<String, int> countColumnLabels(List<q.Column> columns) {
  final counts = <String, int>{};
  for (final col in columns) {
    counts[col.name] = (counts[col.name] ?? 0) + 1;
  }
  return counts;
}

Map<String, int> duplicateColumnLabels(List<q.Column> columns) {
  final counts = countColumnLabels(columns);
  return {
    for (final entry in counts.entries)
      if (entry.value > 1) entry.key: entry.value,
  };
}

List<ResultColumnInfo> analyzeResultColumns(List<q.Column> columns) {
  final counts = countColumnLabels(columns);
  return [
    for (var i = 0; i < columns.length; i++)
      ResultColumnInfo(
        index: i,
        name: columns[i].name,
        typeName: columns[i].typeName,
        kind: columns[i].kind,
        occurrenceCount: counts[columns[i].name] ?? 0,
      ),
  ];
}

String duplicateColumnMessage(String label, int count) {
  final safeAlias = label.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
  final alias = safeAlias.isEmpty ? 'col_2' : 'b_$safeAlias';
  final display = label.isEmpty ? '(unnamed)' : label;
  return '`$display` appears $count times in the result; give each an alias, '
      'for example `b.$display AS $alias`';
}

List<String> validateChartSpecColumns(
  TileChartSpec spec,
  List<q.Column> columns,
) {
  if (columns.isEmpty) return const [];
  final counts = countColumnLabels(columns);
  final errors = <String>[];
  final seenErrors = <String>{};

  void check(String label) {
    if (label.isEmpty) return;
    final count = counts[label] ?? 0;
    if (count > 1 && seenErrors.add('dup:$label')) {
      errors.add(duplicateColumnMessage(label, count));
    } else if (count == 0 && seenErrors.add('missing:$label')) {
      errors.add('Column "$label" is missing from the result.');
    }
  }

  switch (spec) {
    case LineChartSpec(:final xColumn, :final yColumns, :final seriesColumn):
      check(xColumn);
      for (final y in yColumns) {
        check(y);
      }
      check(seriesColumn);
    case BarChartSpec(
      :final categoryColumn,
      :final valueColumns,
      :final seriesColumn,
    ):
      check(categoryColumn);
      for (final v in valueColumns) {
        check(v);
      }
      check(seriesColumn);
    case PieChartSpec(:final labelColumn, :final valueColumn):
      check(labelColumn);
      check(valueColumn);
    case KpiChartSpec(:final valueColumn):
      check(valueColumn);
    case TableChartSpec(:final columns):
      // Table tiles show every column when unmapped; duplicates only matter
      // when specific columns are explicitly picked.
      for (final col in columns) {
        check(col);
      }
  }
  return errors;
}

ChartSuggestion suggestChart(pb.ChartData data) {
  final analyzed = analyzeResultColumns(data.columns);
  final mappable = [
    for (final col in analyzed)
      if (col.isMappable) col,
  ];
  final numeric = [
    for (final col in mappable)
      if (col.isNumeric) col,
  ];
  final timestamps = [
    for (final col in mappable)
      if (col.isTimestamp) col,
  ];
  final texts = [
    for (final col in mappable)
      if (col.isText) col,
  ];

  if (timestamps.isNotEmpty && numeric.isNotEmpty) {
    final x = timestamps.first;
    final series = _suggestLineSeries(data, x, numeric, texts);
    return ChartSuggestion(
      spec: LineChartSpec(
        xColumn: x.name,
        yColumns: [for (final c in numeric) c.name],
        seriesColumn: series,
      ),
      reason: 'Timestamp and numeric columns',
    );
  }

  if (data.rows.length == 1 &&
      numeric.isNotEmpty &&
      analyzed.every((c) => c.isMappable && c.isNumeric)) {
    return ChartSuggestion(
      spec: KpiChartSpec(valueColumn: numeric.first.name),
      reason: '1 row of numeric values',
    );
  }

  if (texts.isNotEmpty && numeric.isNotEmpty) {
    if (texts.length == 1 &&
        numeric.length == 1 &&
        data.rows.isNotEmpty &&
        data.rows.length <= 8) {
      final categories = _distinctTextValues(data, texts.first.index);
      if (categories <= 8) {
        return ChartSuggestion(
          spec: PieChartSpec(
            labelColumn: texts.first.name,
            valueColumn: numeric.first.name,
          ),
          reason:
              '${data.rows.length} ${data.rows.length == 1 ? 'category' : 'categories'} and 1 numeric column',
        );
      }
    }
    return ChartSuggestion(
      spec: BarChartSpec(
        categoryColumn: texts.first.name,
        valueColumns: [for (final c in numeric) c.name],
        seriesColumn: texts.length >= 2 && numeric.length == 1
            ? texts[1].name
            : '',
      ),
      reason: 'Text and numeric columns',
    );
  }

  return const ChartSuggestion(
    spec: TableChartSpec(),
    reason: 'Default table view',
  );
}

TileChartSpec defaultSpecForType(
  ChartType type,
  List<q.Column> columns, {
  pb.ChartData? data,
}) {
  final analyzed = analyzeResultColumns(columns);
  final mappable = [
    for (final col in analyzed)
      if (col.isMappable) col,
  ];
  final numeric = [
    for (final col in mappable)
      if (col.isNumeric) col,
  ];
  final timestamps = [
    for (final col in mappable)
      if (col.isTimestamp) col,
  ];
  final texts = [
    for (final col in mappable)
      if (col.isText) col,
  ];

  switch (type) {
    case ChartType.line:
      final x =
          timestamps.firstOrNull ??
          (numeric.length >= 2 ? numeric.first : mappable.firstOrNull);
      final ys = [
        for (final c in numeric)
          if (c.index != x?.index) c.name,
      ];
      final series = data != null && x != null
          ? _suggestLineSeries(data, x, numeric, texts)
          : '';
      return LineChartSpec(
        xColumn: x?.name ?? '',
        yColumns: ys.isNotEmpty ? ys : [for (final c in numeric) c.name],
        seriesColumn: series,
      );
    case ChartType.bar:
      final cat =
          texts.firstOrNull ??
          mappable.where((c) => !c.isNumeric).firstOrNull ??
          mappable.firstOrNull;
      final vals = [
        for (final c in numeric)
          if (c.index != cat?.index) c.name,
      ];
      final series = texts.length >= 2 && vals.length == 1
          ? texts.where((c) => c.index != cat?.index).firstOrNull?.name ?? ''
          : '';
      return BarChartSpec(
        categoryColumn: cat?.name ?? '',
        valueColumns: vals,
        seriesColumn: series,
      );
    case ChartType.pie:
      final label =
          texts.firstOrNull ??
          mappable.where((c) => !c.isNumeric).firstOrNull ??
          mappable.firstOrNull;
      final value = numeric
          .where((c) => c.index != label?.index)
          .firstOrNull
          ?.name;
      return PieChartSpec(
        labelColumn: label?.name ?? '',
        valueColumn: value ?? '',
      );
    case ChartType.kpi:
      return KpiChartSpec(valueColumn: numeric.firstOrNull?.name ?? '');
    case ChartType.table:
      return const TableChartSpec();
  }
}

int _distinctTextValues(pb.ChartData data, int colIndex) {
  final seen = <String>{};
  for (final row in data.rows) {
    if (colIndex >= row.values.length) {
      seen.add('NULL');
      continue;
    }
    final v = row.values[colIndex];
    seen.add(v.hasTextValue() ? v.textValue : v.toString());
  }
  return seen.length;
}

String _suggestLineSeries(
  pb.ChartData data,
  ResultColumnInfo xCol,
  List<ResultColumnInfo> numeric,
  List<ResultColumnInfo> texts,
) {
  if (texts.length != 1 || numeric.length != 1 || data.rows.length < 2) {
    return '';
  }
  final seenX = <String>{};
  var xRepeats = false;
  final seriesValues = <String>{};
  final seriesIdx = texts.first.index;
  for (final row in data.rows) {
    if (xCol.index < row.values.length) {
      final xKey = _valueKey(row.values[xCol.index]);
      if (!seenX.add(xKey)) xRepeats = true;
    }
    if (seriesIdx < row.values.length) {
      seriesValues.add(_valueKey(row.values[seriesIdx]));
    }
  }
  if (xRepeats && seriesValues.isNotEmpty && seriesValues.length <= 12) {
    return texts.first.name;
  }
  return '';
}

String _valueKey(q.Value v) => switch (v.whichKind()) {
  q.Value_Kind.timestampValue =>
    'ts:${v.timestampValue.seconds}:${v.timestampValue.nanos}',
  q.Value_Kind.intValue => 'i:${v.intValue}',
  q.Value_Kind.doubleValue => 'd:${v.doubleValue}',
  q.Value_Kind.decimalValue => 'dec:${v.decimalValue}',
  q.Value_Kind.textValue => 't:${v.textValue}',
  q.Value_Kind.boolValue => 'b:${v.boolValue}',
  q.Value_Kind.uuidValue => 'u:${v.uuidValue}',
  _ => 'null',
};
