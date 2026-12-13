import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;
import 'package:queravue/features/dashboard/application/tile_prefill.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';
import 'package:queravue/features/editor/application/query_run.dart';
import 'package:queravue/features/editor/domain/query_models.dart';

void main() {
  test('result rows become chart data with the matching value kinds', () {
    const columns = [
      ResultColumn(name: 'n', kind: ColumnKind.integer),
      ResultColumn(name: 'price', kind: ColumnKind.decimal),
      ResultColumn(name: 'at', kind: ColumnKind.timestamptz),
      ResultColumn(name: 'label', kind: ColumnKind.text),
      ResultColumn(name: 'raw', kind: ColumnKind.bytes),
    ];
    final at = DateTime.utc(2026, 12, 13, 10);
    final data = chartDataFromRows(
      columns,
      [
        [
          1,
          '9.50',
          at,
          'a',
          Uint8List.fromList([1]),
        ],
        [null, null, null, null],
      ],
      truncated: true,
      rowCountSeen: 7000,
    );
    expect(data.columns.map((c) => c.kind), [
      q.ValueKind.VALUE_KIND_INT,
      q.ValueKind.VALUE_KIND_DECIMAL,
      q.ValueKind.VALUE_KIND_TIMESTAMPTZ,
      q.ValueKind.VALUE_KIND_TEXT,
      q.ValueKind.VALUE_KIND_BYTES,
    ]);
    final first = data.rows.first.values;
    expect(first[0].intValue.toInt(), 1);
    expect(first[1].decimalValue, '9.50');
    expect(first[2].timestampValue.toDateTime().toUtc(), at);
    expect(first[3].textValue, 'a');
    expect(first[4].bytesValue, [1]);
    expect(data.rows.last.values.every((v) => v.hasNullValue()), isTrue);
    expect((data.truncated, data.rowCountSeen.toInt()), (true, 7000));
  });

  test('a prefilled tile suggests a chart only when it has data', () {
    final none = prefilledTile(
      connection: 'c2',
      query: const SavedQuerySource('q.sql'),
    );
    expect(none.chart, isA<TableChartSpec>());
    final kpi = prefilledTile(
      connection: 'c2',
      query: const InlineQuerySource('select 42'),
      data: chartDataFromRows(
        const [ResultColumn(name: 'v', kind: ColumnKind.integer)],
        const [
          [42],
        ],
      ),
    );
    expect(kpi.chart, isA<KpiChartSpec>());
  });

  test('the statement text of a result comes from the text that ran', () {
    const run = QueryRunState(
      sentText: 'select 1; select 2 ',
      plan: [TextSpanRange(0, 8), TextSpanRange(10, 19)],
    );
    expect(run.statementTextOf(0), 'select 1');
    expect(run.statementTextOf(1), 'select 2');
    expect(run.statementTextOf(2), isNull);
    expect(
      const QueryRunState(plan: [TextSpanRange(0, 50)]).statementTextOf(0),
      isNull,
    );
  });
}
