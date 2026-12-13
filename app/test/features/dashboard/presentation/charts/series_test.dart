import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;
import 'package:queravue/features/dashboard/presentation/charts/chart_series.dart';
import 'package:queravue/features/dashboard/presentation/charts/chart_geometry.dart';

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
}
