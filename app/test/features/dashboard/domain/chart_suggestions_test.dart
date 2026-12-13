import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;
import 'package:queravue/features/dashboard/domain/chart_suggestions.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';

q.Column _col(String name, q.ValueKind kind) =>
    q.Column(name: name, kind: kind);

q.Row _row(List<Object?> cells) => q.Row(
  values: [
    for (final v in cells)
      switch (v) {
        null => q.Value(),
        final int n => q.Value(intValue: Int64(n)),
        final double d => q.Value(doubleValue: d),
        final String s => q.Value(textValue: s),
        final bool b => q.Value(boolValue: b),
        _ => q.Value(textValue: '$v'),
      },
  ],
);

pb.ChartData _data(
  List<(String, q.ValueKind)> cols,
  List<List<Object?>> rows,
) => pb.ChartData(
  columns: [for (final (name, kind) in cols) _col(name, kind)],
  rows: [for (final r in rows) _row(r)],
);

void main() {
  group('suggestChart table', () {
    final cases = <({String name, pb.ChartData data, TileChartSpec expected})>[
      (
        name: 'timestamp + single number -> line',
        data: _data(
          [
            ('ts', q.ValueKind.VALUE_KIND_TIMESTAMPTZ),
            ('cpu', q.ValueKind.VALUE_KIND_FLOAT),
          ],
          [
            ['2026-12-01T00:00:00Z', 12.5],
            ['2026-12-01T00:01:00Z', 15.0],
          ],
        ),
        expected: LineChartSpec(xColumn: 'ts', yColumns: const ['cpu']),
      ),
      (
        name: 'timestamp + multiple numbers -> multi-line',
        data: _data(
          [
            ('ts', q.ValueKind.VALUE_KIND_TIMESTAMPTZ),
            ('read_iops', q.ValueKind.VALUE_KIND_INT),
            ('write_iops', q.ValueKind.VALUE_KIND_DECIMAL),
          ],
          [
            ['2026-12-01T00:00:00Z', 100, 40],
          ],
        ),
        expected: LineChartSpec(
          xColumn: 'ts',
          yColumns: const ['read_iops', 'write_iops'],
        ),
      ),
      (
        name:
            'timestamp + repeated x + text series + number -> line with series',
        data: _data(
          [
            ('ts', q.ValueKind.VALUE_KIND_TIMESTAMPTZ),
            ('region', q.ValueKind.VALUE_KIND_TEXT),
            ('qps', q.ValueKind.VALUE_KIND_INT),
          ],
          [
            ['2026-12-01T00:00:00Z', 'us', 10],
            ['2026-12-01T00:00:00Z', 'eu', 20],
            ['2026-12-01T00:01:00Z', 'us', 15],
          ],
        ),
        expected: LineChartSpec(
          xColumn: 'ts',
          yColumns: const ['qps'],
          seriesColumn: 'region',
        ),
      ),
      (
        name: '1 row of 1 number -> KPI',
        data: _data(
          [('active_connections', q.ValueKind.VALUE_KIND_INT)],
          [
            [42],
          ],
        ),
        expected: KpiChartSpec(valueColumn: 'active_connections'),
      ),
      (
        name: '1 row of multiple numbers -> KPI on first number',
        data: _data(
          [
            ('active', q.ValueKind.VALUE_KIND_INT),
            ('idle', q.ValueKind.VALUE_KIND_FLOAT),
          ],
          [
            [12, 30.5],
          ],
        ),
        expected: KpiChartSpec(valueColumn: 'active'),
      ),
      (
        name: '<= 8 categories + 1 number -> pie (3 rows)',
        data: _data(
          [
            ('status', q.ValueKind.VALUE_KIND_TEXT),
            ('count', q.ValueKind.VALUE_KIND_INT),
          ],
          [
            ['active', 12],
            ['idle', 5],
            ['waiting', 2],
          ],
        ),
        expected: const PieChartSpec(
          labelColumn: 'status',
          valueColumn: 'count',
        ),
      ),
      (
        name: 'exactly 8 categories + 1 number -> pie',
        data: _data(
          [
            ('cat', q.ValueKind.VALUE_KIND_TEXT),
            ('n', q.ValueKind.VALUE_KIND_INT),
          ],
          [
            for (var i = 0; i < 8; i++) ['c$i', i + 1],
          ],
        ),
        expected: const PieChartSpec(labelColumn: 'cat', valueColumn: 'n'),
      ),
      (
        name: '9 categories + 1 number -> bar',
        data: _data(
          [
            ('cat', q.ValueKind.VALUE_KIND_TEXT),
            ('n', q.ValueKind.VALUE_KIND_INT),
          ],
          [
            for (var i = 0; i < 9; i++) ['c$i', i + 1],
          ],
        ),
        expected: BarChartSpec(
          categoryColumn: 'cat',
          valueColumns: const ['n'],
        ),
      ),
      (
        name: 'text + multiple numbers (<= 8 rows) -> bar',
        data: _data(
          [
            ('region', q.ValueKind.VALUE_KIND_TEXT),
            ('revenue', q.ValueKind.VALUE_KIND_DECIMAL),
            ('cost', q.ValueKind.VALUE_KIND_DECIMAL),
          ],
          [
            ['us', 100, 60],
            ['eu', 80, 50],
          ],
        ),
        expected: BarChartSpec(
          categoryColumn: 'region',
          valueColumns: const ['revenue', 'cost'],
        ),
      ),
      (
        name: 'text + number with 0 rows -> bar',
        data: _data([
          ('region', q.ValueKind.VALUE_KIND_TEXT),
          ('count', q.ValueKind.VALUE_KIND_INT),
        ], []),
        expected: BarChartSpec(
          categoryColumn: 'region',
          valueColumns: const ['count'],
        ),
      ),
      (
        name: '2 text + 1 number -> bar with series',
        data: _data(
          [
            ('day', q.ValueKind.VALUE_KIND_TEXT),
            ('env', q.ValueKind.VALUE_KIND_TEXT),
            ('errors', q.ValueKind.VALUE_KIND_INT),
          ],
          [
            ['Mon', 'prod', 2],
            ['Mon', 'stage', 5],
          ],
        ),
        expected: BarChartSpec(
          categoryColumn: 'day',
          valueColumns: const ['errors'],
          seriesColumn: 'env',
        ),
      ),
      (
        name: 'text only -> table fallback',
        data: _data(
          [
            ('name', q.ValueKind.VALUE_KIND_TEXT),
            ('state', q.ValueKind.VALUE_KIND_TEXT),
          ],
          [
            ['worker', 'running'],
          ],
        ),
        expected: const TableChartSpec(),
      ),
      (
        name: 'multi-row numbers without timestamp or text -> table fallback',
        data: _data(
          [
            ('bucket', q.ValueKind.VALUE_KIND_INT),
            ('count', q.ValueKind.VALUE_KIND_INT),
          ],
          [
            [1, 10],
            [2, 20],
          ],
        ),
        expected: const TableChartSpec(),
      ),
      (
        name: 'bool + uuid + json -> table fallback',
        data: _data(
          [
            ('id', q.ValueKind.VALUE_KIND_UUID),
            ('ok', q.ValueKind.VALUE_KIND_BOOL),
            ('meta', q.ValueKind.VALUE_KIND_JSON),
          ],
          [
            ['abc', true, '{}'],
          ],
        ),
        expected: const TableChartSpec(),
      ),
      (
        name: 'empty schema -> table fallback',
        data: _data([], []),
        expected: const TableChartSpec(),
      ),
      (
        name: 'unmapped duplicate id does not prevent line suggestion',
        data: _data(
          [
            ('id', q.ValueKind.VALUE_KIND_INT),
            ('id', q.ValueKind.VALUE_KIND_INT),
            ('ts', q.ValueKind.VALUE_KIND_TIMESTAMPTZ),
            ('latency', q.ValueKind.VALUE_KIND_FLOAT),
          ],
          [
            [1, 2, '2026-12-01T00:00:00Z', 4.5],
          ],
        ),
        expected: LineChartSpec(xColumn: 'ts', yColumns: const ['latency']),
      ),
      (
        name:
            'duplicate timestamp label falls back instead of mapping duplicate',
        data: _data(
          [
            ('ts', q.ValueKind.VALUE_KIND_TIMESTAMPTZ),
            ('ts', q.ValueKind.VALUE_KIND_TIMESTAMPTZ),
            ('state', q.ValueKind.VALUE_KIND_TEXT),
            ('n', q.ValueKind.VALUE_KIND_INT),
          ],
          [
            ['2026-12-01', '2026-12-02', 'ok', 3],
          ],
        ),
        expected: const PieChartSpec(labelColumn: 'state', valueColumn: 'n'),
      ),
      (
        name: 'duplicate numeric label on 1-row result falls back to table',
        data: _data(
          [
            ('count', q.ValueKind.VALUE_KIND_INT),
            ('count', q.ValueKind.VALUE_KIND_INT),
          ],
          [
            [1, 2],
          ],
        ),
        expected: const TableChartSpec(),
      ),
    ];

    for (final c in cases) {
      test(c.name, () {
        expect(suggestChart(c.data).spec, c.expected);
      });
    }
  });

  group('duplicate column labels (ADR 0037 §12)', () {
    test(
      'analyzeResultColumns marks duplicate and empty labels unmappable',
      () {
        final cols = [
          _col('id', q.ValueKind.VALUE_KIND_INT),
          _col('id', q.ValueKind.VALUE_KIND_INT),
          _col('name', q.ValueKind.VALUE_KIND_TEXT),
          _col('', q.ValueKind.VALUE_KIND_TEXT),
        ];
        final analyzed = analyzeResultColumns(cols);
        expect(analyzed[0].isDuplicate, isTrue);
        expect(analyzed[0].isMappable, isFalse);
        expect(analyzed[0].occurrenceCount, 2);
        expect(analyzed[1].isDuplicate, isTrue);
        expect(analyzed[1].isMappable, isFalse);
        expect(analyzed[2].isDuplicate, isFalse);
        expect(analyzed[2].isMappable, isTrue);
        expect(analyzed[3].isMappable, isFalse);

        expect(duplicateColumnLabels(cols), {'id': 2});
        expect(
          duplicateColumnMessage('id', 2),
          '`id` appears 2 times in the result; give each an alias, for example `b.id AS b_id`',
        );
      },
    );

    test(
      'validateChartSpecColumns flags mapped duplicates and missing columns',
      () {
        final cols = [
          _col('id', q.ValueKind.VALUE_KIND_INT),
          _col('id', q.ValueKind.VALUE_KIND_INT),
          _col('total', q.ValueKind.VALUE_KIND_INT),
        ];
        final errors = validateChartSpecColumns(
          LineChartSpec(xColumn: 'id', yColumns: const ['total', 'missing_y']),
          cols,
        );
        expect(errors, hasLength(2));
        expect(errors[0], contains('`id` appears 2 times'));
        expect(errors[0], contains('b.id AS b_id'));
        expect(errors[1], contains('"missing_y" is missing'));

        expect(validateChartSpecColumns(const TableChartSpec(), cols), isEmpty);
        expect(
          validateChartSpecColumns(TableChartSpec.withColumns(['id']), cols),
          hasLength(1),
        );
      },
    );

    test('defaultSpecForType skips duplicate labels across chart types', () {
      final cols = [
        _col('id', q.ValueKind.VALUE_KIND_INT),
        _col('id', q.ValueKind.VALUE_KIND_INT),
        _col('ts', q.ValueKind.VALUE_KIND_TIMESTAMPTZ),
        _col('label', q.ValueKind.VALUE_KIND_TEXT),
        _col('val', q.ValueKind.VALUE_KIND_FLOAT),
      ];
      expect(
        defaultSpecForType(ChartType.line, cols),
        LineChartSpec(xColumn: 'ts', yColumns: const ['val']),
      );
      expect(
        defaultSpecForType(ChartType.bar, cols),
        BarChartSpec(categoryColumn: 'label', valueColumns: const ['val']),
      );
      expect(
        defaultSpecForType(ChartType.pie, cols),
        const PieChartSpec(labelColumn: 'label', valueColumn: 'val'),
      );
      expect(
        defaultSpecForType(ChartType.kpi, cols),
        KpiChartSpec(valueColumn: 'val'),
      );
      expect(defaultSpecForType(ChartType.table, cols), const TableChartSpec());
    });
  });
}
