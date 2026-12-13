import 'dart:math' as math;
import 'dart:ui';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/struct.pbenum.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;
import 'package:queravue/features/dashboard/presentation/charts/chart_geometry.dart';
import 'package:queravue/features/dashboard/presentation/charts/chart_series.dart';
import 'package:queravue/features/dashboard/presentation/charts/chart_values.dart';
import 'package:queravue/features/dashboard/presentation/charts/kpi_tile.dart';
import 'package:queravue/features/dashboard/presentation/charts/pie_chart.dart';
import 'package:queravue/features/dashboard/presentation/charts/table_tile.dart';

import 'fixtures.dart';

void main() {
  test('line x recognizes local dates, zoned timestamps and numeric text', () {
    ChartSeriesData build(String text) => ChartSeriesData.line(
      dataFor(
        ['x', 'East'],
        [
          [text, 1],
        ],
      ),
      line().line,
    );
    for (final (text, date) in [
      ('2026-01-02', DateTime(2026, 1, 2)),
      ('2026-01-02T02:00:00+02:00', DateTime.utc(2026, 1, 2)),
    ]) {
      final result = build(text);
      expect(result.time, isTrue);
      expect(result.series.single.points.single.x, date.millisecondsSinceEpoch);
    }
    expect(build('123').series.single.points.single.x, 123);
    expect(build('123').time, isFalse);
  });
  test('value mappings retain first occurrence order for lines and bars', () {
    final data = dataFor(
      ['x', 'East', 'West'],
      [
        [0, 3, 4],
      ],
    );
    final names = ['West', 'East', 'West'];
    for (final result in [
      ChartSeriesData.line(data, pb.LineChart(xColumn: 'x', yColumns: names)),
      ChartSeriesData.bar(
        data,
        pb.BarChart(categoryColumn: 'x', valueColumns: names),
      ),
    ]) {
      expect(result.series.map((s) => s.name), ['West', 'East']);
      expect(result.series.map((s) => s.points.single.y), [4, 3]);
    }
  });
  test(
    'split by series, stable x order, explicit nulls and sparse categories',
    () {
      final d = dataFor(
        ['x', 'y', 'group', 'extra', 'extra'],
        [
          [2, null, 'a'],
          [1, 4, 'b'],
          [1, 2, 'a'],
          [3, 1, 'b'],
        ],
      );
      final lines = ChartSeriesData.line(
        d,
        pb.LineChart(xColumn: 'x', yColumns: ['y'], seriesColumn: 'group'),
      );
      expect(lines.series.map((s) => s.name), ['a', 'b']);
      expect(lines.series.first.points, [(x: 1, y: 2), (x: 2, y: null)]);
      final bars = ChartSeriesData.bar(
        d,
        pb.BarChart(
          categoryColumn: 'x',
          valueColumns: ['y'],
          seriesColumn: 'group',
        ),
      );
      expect(bars.categories, ['2', '1', '3']);
      expect(bars.series.last.points, [(x: 1, y: 4), (x: 2, y: 1)]);
    },
  );
  test('timestamp, decimal and non-finite cells', () {
    final d = dataFor(
      ['x', 'East', 'West'],
      [
        [
          q.Value(timestampValue: Timestamp.fromDateTime(DateTime.utc(1970))),
          q.Value(decimalValue: '1.25'),
          double.infinity,
        ],
      ],
    );
    final result = ChartSeriesData.line(d, line(multi: true).line);
    expect(result.time, isTrue);
    expect(result.series.first.points.single, (x: 0, y: 1.25));
    expect(result.series.last.points.single.y, isNull);
  });
  test('only mapped labels must resolve exactly once', () {
    final d = dataFor(['x', 'East', 'x', 'g', 'g'], []);
    for (final (label, count) in [('x', 2), ('missing', 0), ('g', 2)]) {
      expect(
        () => ChartSeriesData.line(
          d,
          pb.LineChart(
            xColumn: 'East',
            yColumns: ['East'],
            seriesColumn: label,
          ),
        ),
        throwsA(
          isA<ChartColumnError>()
              .having((e) => e.label, 'label', label)
              .having((e) => e.count, 'count', count),
        ),
      );
    }
  });
  test('stacks have separate negative and positive baselines', () {
    final d = dataFor(
      ['x', 'East', 'West'],
      [
        ['a', -5, -2],
        ['b', 4, -1],
        ['c', 2, 4],
      ],
    );
    for (final horizontal in [true, false]) {
      final g = ChartGeometry(
        ChartSeriesData.bar(
          d,
          bar(horizontal: horizontal, multi: true, stacked: true).bar,
        ),
        const Size(400, 200),
      );
      expect((g.y.min, g.y.max), (-7, 6));
      expect(g.paths.length, 2);
      expect(g.paths.last.path.computeMetrics().length, 3);
    }
  });
  test(
    'pie skips null and negative values, preserves zero and null labels',
    () {
      final d = dataFor(
        ['label', 'value'],
        [
          ['Active', 30],
          ['Idle', 0],
          ['Negative', -15],
          ['Unset', null],
          [null, 10],
        ],
      );
      final result = PieChartData.fromProto(d, pie().pie);
      expect(result.total, 40);
      expect(result.slices.map((s) => s.label), ['Active', 'Idle', 'NULL']);
      expect(result.slices.map((s) => s.fraction), [0.75, 0.0, 0.25]);
      expect(result.summary, contains('total 40'));
      expect(result.summary, contains('min Idle 0'));
      expect(result.summary, contains('max Active 30'));
      expect(result.summary, contains('5 rows'));

      final g = PieGeometry(result, const Size(480, 240));
      expect(g.arcs.length, 2);
      expect(g.hitTest(g.center + Offset(0, -g.outerRadius * 0.5)), isNotNull);
      expect(g.hitTest(Offset.zero), isNull);

      final donutG = PieGeometry(
        PieChartData.fromProto(d, pie(donut: true).pie),
        const Size(480, 240),
      );
      expect(donutG.hitTest(donutG.center), isNull);
      expect(
        donutG.hitTest(
          donutG.center +
              Offset(0, -(donutG.innerRadius + donutG.outerRadius) / 2),
        ),
        0,
      );
    },
  );
  test('pie handles all-zero, single-slice and column errors', () {
    final zeros = dataFor(
      ['label', 'value'],
      [
        ['A', 0],
        ['B', -2],
        ['C', null],
      ],
    );
    final emptyPie = PieChartData.fromProto(zeros, pie().pie);
    expect(emptyPie.total, 0);
    expect(PieGeometry(emptyPie, const Size(300, 200)).arcs, isEmpty);

    final single = dataFor(
      ['label', 'value'],
      [
        ['Only', 12],
      ],
    );
    final singleGeom = PieGeometry(
      PieChartData.fromProto(single, pie().pie),
      const Size(300, 200),
    );
    expect(singleGeom.arcs.single.sweepAngle, closeTo(2 * math.pi, 1e-6));

    final dup = dataFor(['label', 'label', 'value'], []);
    expect(
      () => PieChartData.fromProto(dup, pie().pie),
      throwsA(
        isA<ChartColumnError>()
            .having((e) => e.label, 'label', 'label')
            .having((e) => e.count, 'count', 2),
      ),
    );
    expect(
      () => PieChartData.fromProto(
        dataFor(['label', 'value'], []),
        pie(valueColumn: 'missing').pie,
      ),
      throwsA(
        isA<ChartColumnError>()
            .having((e) => e.label, 'label', 'missing')
            .having((e) => e.count, 'count', 0),
      ),
    );
  });
  test('kpi resolves thresholds, delta, sparkline and null first row', () {
    final thresholds = [
      pb.KpiThreshold(
        atLeast: 99,
        tone: pb.ThresholdTone.THRESHOLD_TONE_POSITIVE,
      ),
      pb.KpiThreshold(
        atLeast: 0,
        tone: pb.ThresholdTone.THRESHOLD_TONE_CRITICAL,
      ),
      pb.KpiThreshold(
        atLeast: 90,
        tone: pb.ThresholdTone.THRESHOLD_TONE_WARNING,
      ),
    ];
    final d = dataFor(
      ['value'],
      [
        [94.5],
      ],
    );
    final spec = kpi(
      unit: '%',
      showDelta: true,
      showSparkline: true,
      thresholds: thresholds,
    ).kpi;
    final data = KpiData.fromProto(
      d,
      spec,
      previousValue: 90.0,
      accumulatedPoints: [88.0, null, 90.0, 94.5],
    );
    expect(data.formattedValue, '94.5 %');
    expect(data.delta, closeTo(4.5, 1e-9));
    expect(data.deltaPercent, closeTo(5.0, 1e-9));
    expect(data.tone, pb.ThresholdTone.THRESHOLD_TONE_WARNING);
    expect(data.sparkline, [88.0, null, 90.0, 94.5]);
    expect(data.summary, contains('latest 94.5 %'));
    expect(data.summary, contains('min 88 %'));
    expect(data.summary, contains('max 94.5 %'));
    expect(data.summary, contains('Warning'));

    final nullRow = dataFor(
      ['value'],
      [
        [null],
      ],
    );
    final nullKpi = KpiData.fromProto(nullRow, spec, previousValue: 90.0);
    expect(nullKpi.formattedValue, '—');
    expect(nullKpi.delta, isNull);
    expect(nullKpi.tone, pb.ThresholdTone.THRESHOLD_TONE_UNSPECIFIED);
  });
  test(
    'table allows unmapped duplicate columns and validates filtered ones',
    () {
      final dup = dataFor(
        ['id', 'id', 'name'],
        [
          [1, 2, 'ok'],
        ],
      );
      final all = TableTileData.fromProto(dup);
      expect(all.columns.map((c) => c.index), [0, 1, 2]);
      expect(
        () => TableTileData.fromProto(dup, columnsFilter: ['id']),
        throwsA(
          isA<ChartColumnError>()
              .having((e) => e.label, 'label', 'id')
              .having((e) => e.count, 'count', 2),
        ),
      );
      final filtered = TableTileData.fromProto(dup, columnsFilter: ['name']);
      expect(filtered.columns.single.index, 2);
    },
  );
  test(
    'cell display formats every protobuf Value kind and bounds long strings',
    () {
      final ts = Timestamp.fromDateTime(DateTime(2026, 1, 2, 3, 4, 5));
      expect(chartCellDisplay(null), (text: 'NULL', isNull: true));
      expect(chartCellDisplay(q.Value(nullValue: NullValue.NULL_VALUE)), (
        text: 'NULL',
        isNull: true,
      ));
      expect(chartCellDisplay(q.Value(boolValue: true)), (
        text: 'true',
        isNull: false,
      ));
      expect(chartCellDisplay(q.Value(intValue: Int64(42))), (
        text: '42',
        isNull: false,
      ));
      expect(chartCellDisplay(q.Value(doubleValue: 1234.5)), (
        text: '1,234.5',
        isNull: false,
      ));
      expect(chartCellDisplay(q.Value(decimalValue: '99.95')), (
        text: '99.95',
        isNull: false,
      ));
      expect(chartCellDisplay(q.Value(bytesValue: [0xde, 0xad, 0xbe, 0xef])), (
        text: r'\xdeadbeef',
        isNull: false,
      ));
      expect(
        chartCellDisplay(q.Value(timestampValue: ts)).text,
        contains('2026-01-02'),
      );
      expect(
        chartCellDisplay(
          q.Value(
            arrayValue: q.ArrayValue(
              values: [
                q.Value(intValue: Int64(1)),
                q.Value(),
              ],
            ),
          ),
        ).text,
        '[1, NULL]',
      );
      final long = chartCellDisplay(q.Value(textValue: 'a\nb\t${'x' * 300}'))
          .text;
      expect(long.length, lessThanOrEqualTo(201));
      expect(long, endsWith('…'));
      expect(long, isNot(contains('\n')));
    },
  );
}
