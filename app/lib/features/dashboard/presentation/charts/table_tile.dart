import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;

import 'chart_format.dart';
import 'chart_values.dart';

const int _sampleRowsForWidth = 40;

typedef TableTileColumn = ({int index, String name, bool numeric});

class TableTileData {
  TableTileData._({
    required this.data,
    required this.columns,
    required this.widths,
    required this.summary,
  });

  final pb.ChartData data;
  final List<TableTileColumn> columns;
  final List<double> widths;
  final String summary;

  factory TableTileData.fromProto(
    pb.ChartData data, {
    List<String> columnsFilter = const [],
  }) {
    final indices = <int>[];
    if (columnsFilter.isEmpty) {
      for (var i = 0; i < data.columns.length; i++) {
        indices.add(i);
      }
    } else {
      for (final name in columnsFilter) {
        indices.add(resolveChartColumn(data, name));
      }
    }

    final columns = <TableTileColumn>[
      for (final idx in indices)
        (
          index: idx,
          name: data.columns[idx].name,
          numeric: _columnIsNumeric(data, idx, data.columns[idx].kind),
        ),
    ];

    final widths = <double>[
      for (final col in columns) _estimateColumnWidth(data, col),
    ];

    final summary = _buildSummary(data, columns);
    return TableTileData._(
      data: data,
      columns: columns,
      widths: widths,
      summary: summary,
    );
  }

  static bool _columnIsNumeric(pb.ChartData data, int idx, q.ValueKind kind) {
    if (kind != q.ValueKind.VALUE_KIND_UNSPECIFIED) {
      return isNumericValueKind(kind);
    }
    var seenNonNull = false;
    final limit = math.min(data.rows.length, 10);
    for (var r = 0; r < limit; r++) {
      final cell = chartCellAt(data.rows[r], idx);
      if (isChartNull(cell)) continue;
      seenNonNull = true;
      final k = cell!.whichKind();
      if (k != q.Value_Kind.intValue &&
          k != q.Value_Kind.doubleValue &&
          k != q.Value_Kind.decimalValue) {
        return false;
      }
    }
    return seenNonNull;
  }

  static double _estimateColumnWidth(pb.ChartData data, TableTileColumn col) {
    var maxChars = col.name.length;
    final limit = math.min(data.rows.length, _sampleRowsForWidth);
    for (var r = 0; r < limit; r++) {
      final text = chartCellDisplay(chartCellAt(data.rows[r], col.index)).text;
      if (text.length > maxChars) maxChars = text.length;
    }
    final minW = col.numeric ? 76.0 : 96.0;
    return (maxChars * 7.5 + 24).clamp(minW, 240.0).toDouble();
  }

  static String _buildSummary(
    pb.ChartData data,
    List<TableTileColumn> columns,
  ) {
    final rowCount = data.rows.length;
    final trunc = data.truncated ? ', truncated' : '';
    final colWord = columns.length == 1 ? 'column' : 'columns';
    if (columns.isEmpty || rowCount == 0) {
      return 'Table with ${columns.length} $colWord, latest no value, min no value, max no value. $rowCount rows$trunc';
    }

    final numCol = columns.where((c) => c.numeric).firstOrNull;
    if (numCol != null) {
      double? low, high, latest;
      for (final row in data.rows) {
        final v = chartNumber(chartCellAt(row, numCol.index));
        if (v == null) continue;
        latest = v;
        low = math.min(low ?? v, v);
        high = math.max(high ?? v, v);
      }
      String show(double? v) => v == null ? 'no value' : ChartFormat.number(v);
      return 'Table with ${columns.length} $colWord, ${numCol.name} latest ${show(latest)}, min ${show(low)}, max ${show(high)}. $rowCount rows$trunc';
    }

    final firstCol = columns.first;
    final latestCell = chartCellDisplay(
      chartCellAt(data.rows.last, firstCol.index),
    ).text;
    return 'Table with ${columns.length} $colWord, latest $latestCell, min no value, max no value. $rowCount rows$trunc';
  }
}

class TableTile extends StatelessWidget {
  const TableTile({
    super.key,
    required this.tableData,
    this.scrollController,
  });

  final TableTileData tableData;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final textScaler = MediaQuery.textScalerOf(context);
    final textScale = math.max(1.0, textScaler.scale(12.0) / 12.0);
    final rowHeight = math.max(28.0, textScaler.scale(14.0) + 14.0);
    final baseStyle = (theme.textTheme.bodySmall ?? const TextStyle(fontSize: 12))
        .copyWith(
          color: scheme.onSurface,
          fontFeatures: const [FontFeature.tabularFigures()],
        );
    final headerStyle = baseStyle.copyWith(fontWeight: FontWeight.w600);
    final nullStyle = baseStyle.copyWith(
      color: scheme.onSurfaceVariant,
      fontStyle: FontStyle.italic,
    );
    final stripeColor = scheme.surfaceContainerLow.withValues(alpha: 0.5);
    final dividerColor = scheme.outlineVariant.withValues(alpha: 0.45);

    final data = tableData.data;
    final columns = tableData.columns;
    final scaledWidths = [for (final w in tableData.widths) w * textScale];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final rawTotal = scaledWidths.fold(0.0, (a, b) => a + b);
              final availWidth = constraints.maxWidth.isFinite
                  ? constraints.maxWidth
                  : rawTotal;
              final List<double> effectiveWidths;
              if (columns.isNotEmpty && rawTotal > 0 && rawTotal < availWidth) {
                final scale = availWidth / rawTotal;
                effectiveWidths = [for (final w in scaledWidths) w * scale];
              } else {
                effectiveWidths = scaledWidths;
              }
              final totalWidth = math.max(
                availWidth,
                effectiveWidths.fold(0.0, (a, b) => a + b),
              );

              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                primary: false,
                child: SizedBox(
                  width: totalWidth,
                  height: constraints.maxHeight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Semantics(
                        container: true,
                        explicitChildNodes: true,
                        child: Container(
                          height: rowHeight,
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            border: Border(
                              bottom: BorderSide(color: scheme.outlineVariant),
                            ),
                          ),
                          child: Row(
                            children: [
                              for (final (i, col) in columns.indexed)
                                Semantics(
                                  container: true,
                                  header: true,
                                  child: SizedBox(
                                    width: effectiveWidths[i],
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      child: Align(
                                        alignment: col.numeric
                                            ? AlignmentDirectional.centerEnd
                                            : AlignmentDirectional.centerStart,
                                        child: Text(
                                          col.name,
                                          style: headerStyle,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      Expanded(
                        child: data.rows.isEmpty
                            ? Semantics(
                                container: true,
                                child: Center(
                                  child: Text(
                                    'No rows',
                                    style: baseStyle.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              )
                            : ListView.builder(
                                controller: scrollController,
                                primary: false,
                                padding: EdgeInsets.zero,
                                itemExtent: rowHeight,
                                itemCount: data.rows.length,
                                itemBuilder: (context, rowIndex) {
                                  final row = data.rows[rowIndex];
                                  return Semantics(
                                    container: true,
                                    explicitChildNodes: true,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: rowIndex.isOdd
                                            ? stripeColor
                                            : null,
                                        border: Border(
                                          bottom: BorderSide(
                                            color: dividerColor,
                                            width: 0.5,
                                          ),
                                        ),
                                      ),
                                      child: Row(
                                        children: [
                                          for (final (i, col)
                                              in columns.indexed)
                                            _TableCell(
                                              columnName: col.name,
                                              width: effectiveWidths[i],
                                              numeric: col.numeric,
                                              display: chartCellDisplay(
                                                chartCellAt(row, col.index),
                                              ),
                                              style: baseStyle,
                                              nullStyle: nullStyle,
                                            ),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        _TableFooter(
          rowCount: data.rows.length,
          truncated: data.truncated,
          scheme: scheme,
          style: theme.textTheme.labelSmall,
        ),
      ],
    );
  }
}

class _TableCell extends StatelessWidget {
  const _TableCell({
    required this.columnName,
    required this.width,
    required this.numeric,
    required this.display,
    required this.style,
    required this.nullStyle,
  });

  final String columnName;
  final double width;
  final bool numeric;
  final ({String text, bool isNull}) display;
  final TextStyle style;
  final TextStyle nullStyle;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: '$columnName: ${display.isNull ? 'empty' : display.text}',
    child: ExcludeSemantics(
      child: SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Align(
            alignment: numeric
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            child: Text(
              display.text,
              style: display.isNull ? nullStyle : style,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
      ),
    ),
  );
}

class _TableFooter extends StatelessWidget {
  const _TableFooter({
    required this.rowCount,
    required this.truncated,
    required this.scheme,
    this.style,
  });

  final int rowCount;
  final bool truncated;
  final ColorScheme scheme;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = truncated
        ? 'Showing first ${ChartFormat.number(rowCount)} rows (truncated)'
        : '${ChartFormat.number(rowCount)} ${rowCount == 1 ? 'row' : 'rows'}';
    return Semantics(
      container: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 24),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            border: Border(
              top: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
          ),
          child: Row(
            children: [
              if (truncated) ...[
                Icon(
                  Icons.info_outline,
                  size: 13,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
              ],
              Expanded(
                child: Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: (style ?? const TextStyle(fontSize: 11)).copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
