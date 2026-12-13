import 'dart:typed_data';

import 'package:fixnum/fixnum.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';
import 'package:protobuf/well_known_types/google/protobuf/struct.pbenum.dart'
    show NullValue;

import '../../../core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/query.pb.dart' as q;
import '../../editor/data/query_repository.dart';
import '../../editor/domain/query_models.dart';
import '../domain/chart_suggestions.dart';
import '../domain/dashboard_models.dart';

const int chartResultRowLimit = 5000;

/// The first [chartResultRowLimit] rows of the spooled result [resultId], read
/// back from the core's spool without running the statement again.
Future<pb.ChartData> spooledResultChartData(
  QueryRepository repo, {
  required String resultId,
  required List<ResultColumn> columns,
}) async {
  final fetched = await repo.fetchRows(resultId, 0, chartResultRowLimit);
  return chartDataFromRows(
    columns,
    fetched.rows,
    truncated: !fetched.done || fetched.rowsSpooled > fetched.rows.length,
    rowCountSeen: fetched.rowsSpooled,
  );
}

pb.ChartData chartDataFromRows(
  List<ResultColumn> columns,
  List<ResultRow> rows, {
  bool truncated = false,
  int? rowCountSeen,
}) => pb.ChartData(
  columns: [
    for (final c in columns)
      q.Column(name: c.name, typeName: c.typeName, kind: _valueKindOf(c.kind)),
  ],
  rows: [
    for (final r in rows)
      q.Row(
        values: [
          for (var i = 0; i < columns.length; i++)
            _valueOf(i < r.length ? r[i] : null, columns[i].kind),
        ],
      ),
  ],
  truncated: truncated,
  rowCountSeen: Int64(rowCountSeen ?? rows.length),
);

DashboardTile prefilledTile({
  required String connection,
  required TileQuery query,
  String title = '',
  pb.ChartData? data,
}) => DashboardTile(
  id: '',
  title: title,
  source: TileSource(connection: connection, query: query),
  chart: data == null ? const TableChartSpec() : suggestChart(data).spec,
);

q.ValueKind _valueKindOf(ColumnKind kind) => switch (kind) {
  ColumnKind.boolean => q.ValueKind.VALUE_KIND_BOOL,
  ColumnKind.integer => q.ValueKind.VALUE_KIND_INT,
  ColumnKind.float => q.ValueKind.VALUE_KIND_FLOAT,
  ColumnKind.decimal => q.ValueKind.VALUE_KIND_DECIMAL,
  ColumnKind.text => q.ValueKind.VALUE_KIND_TEXT,
  ColumnKind.bytes => q.ValueKind.VALUE_KIND_BYTES,
  ColumnKind.timestamptz => q.ValueKind.VALUE_KIND_TIMESTAMPTZ,
  ColumnKind.json => q.ValueKind.VALUE_KIND_JSON,
  ColumnKind.uuid => q.ValueKind.VALUE_KIND_UUID,
  ColumnKind.array => q.ValueKind.VALUE_KIND_ARRAY,
  ColumnKind.unknown => q.ValueKind.VALUE_KIND_UNSPECIFIED,
};

q.Value _valueOf(Object? cell, ColumnKind kind) => switch (cell) {
  null => q.Value(nullValue: NullValue.NULL_VALUE),
  final bool b => q.Value(boolValue: b),
  final int i => q.Value(intValue: Int64(i)),
  final double d => q.Value(doubleValue: d),
  final DateTime t => q.Value(timestampValue: Timestamp.fromDateTime(t)),
  final Uint8List bytes => q.Value(bytesValue: bytes),
  final String s => switch (kind) {
    ColumnKind.decimal => q.Value(decimalValue: s),
    ColumnKind.json => q.Value(jsonValue: s),
    ColumnKind.uuid => q.Value(uuidValue: s),
    _ => q.Value(textValue: s),
  },
  _ => q.Value(textValue: '$cell'),
};
