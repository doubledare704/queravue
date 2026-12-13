import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart'
    as ts;
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;
import 'package:queravue/features/dashboard/domain/accumulate_buffer.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';
import 'package:queravue/features/dashboard/presentation/charts/chart_series.dart';
import 'package:queravue/features/dashboard/presentation/charts/kpi_tile.dart';

pb.ChartData _oneRow(
  double value, {
  DateTime? executedAt,
  String colName = 'connections',
  int elapsedMs = 12,
}) => pb.ChartData(
  columns: [q.Column(name: colName, kind: q.ValueKind.VALUE_KIND_FLOAT)],
  rows: [
    q.Row(values: [q.Value(doubleValue: value)]),
  ],
  elapsedMs: elapsedMs,
  executedAt: executedAt == null
      ? null
      : ts.Timestamp.fromDateTime(executedAt.toUtc()),
);

void main() {
  test('uses default capacity 120 and caps at 720', () {
    expect(
      AccumulateBuffer().capacity,
      DashboardLimits.defaultAccumulatePoints,
    );
    expect(
      AccumulateBuffer(maxPoints: 0).capacity,
      DashboardLimits.defaultAccumulatePoints,
    );
    expect(AccumulateBuffer(maxPoints: -5).capacity, 120);
    expect(
      AccumulateBuffer(maxPoints: 2000).capacity,
      DashboardLimits.maxAccumulatePoints,
    );
    expect(AccumulateBuffer(maxPoints: 45).capacity, 45);
  });

  test('appends one-row results and evicts oldest when full', () {
    final buf = AccumulateBuffer(maxPoints: 3);
    final t0 = DateTime.utc(2026, 12, 13, 12, 0, 0);

    for (var i = 1; i <= 5; i++) {
      final appended = buf.append(
        _oneRow(i.toDouble(), executedAt: t0.add(Duration(seconds: i * 5))),
      );
      expect(appended, isTrue);
    }

    expect(buf.length, 3);
    expect(buf.samples.map((s) => s.row.values.first.doubleValue).toList(), [
      3.0,
      4.0,
      5.0,
    ]);
    expect(buf.samples.first.executedAt, t0.add(const Duration(seconds: 15)));
    expect(buf.samples.last.executedAt, t0.add(const Duration(seconds: 25)));
  });

  test('ignores empty row results and resets on schema change', () {
    final buf = AccumulateBuffer(maxPoints: 10);
    final t0 = DateTime.utc(2026, 12, 13, 12, 0, 0);

    expect(
      buf.append(
        pb.ChartData(
          columns: [
            q.Column(name: 'connections', kind: q.ValueKind.VALUE_KIND_FLOAT),
          ],
        ),
        fallbackTime: t0,
      ),
      isFalse,
    );
    expect(buf.isEmpty, isTrue);

    buf.append(_oneRow(10, executedAt: t0));
    expect(buf.length, 1);

    buf.append(
      _oneRow(
        20,
        executedAt: t0.add(const Duration(seconds: 5)),
        colName: 'active_queries',
      ),
    );
    expect(buf.length, 1);
    expect(buf.columns.single.name, 'active_queries');
  });

  test('produces time-series ChartData compatible with LineChart', () {
    final buf = AccumulateBuffer(maxPoints: 10);
    final t0 = DateTime.utc(2026, 12, 13, 12, 0, 0);

    buf.append(_oneRow(4, executedAt: t0));
    buf.append(_oneRow(8, executedAt: t0.add(const Duration(seconds: 5))));
    buf.append(_oneRow(6, executedAt: t0.add(const Duration(seconds: 10))));

    final chartData = buf.toChartData();
    expect(chartData.columns.map((c) => c.name), [
      'executed_at',
      'connections',
    ]);
    expect(chartData.columns.first.kind, q.ValueKind.VALUE_KIND_TIMESTAMPTZ);
    expect(chartData.rows, hasLength(3));
    expect(chartData.rowCountSeen, Int64(3));

    final seriesData = ChartSeriesData.line(
      chartData,
      pb.LineChart(xColumn: 'executed_at', yColumns: ['connections']),
    );
    expect(seriesData.time, isTrue);
    expect(seriesData.series.single.points.map((p) => p.y), [4.0, 8.0, 6.0]);
  });

  test('does not duplicate executed_at column if query already has one', () {
    final buf = AccumulateBuffer(maxPoints: 5);
    final t0 = DateTime.utc(2026, 12, 13, 12, 0, 0);
    buf.append(
      pb.ChartData(
        columns: [
          q.Column(
            name: 'executed_at',
            kind: q.ValueKind.VALUE_KIND_TIMESTAMPTZ,
          ),
          q.Column(name: 'val', kind: q.ValueKind.VALUE_KIND_INT),
        ],
        rows: [
          q.Row(
            values: [
              q.Value(timestampValue: ts.Timestamp.fromDateTime(t0)),
              q.Value(intValue: Int64(42)),
            ],
          ),
        ],
        executedAt: ts.Timestamp.fromDateTime(t0),
      ),
    );

    final out = buf.toChartData();
    expect(out.columns.map((c) => c.name), ['executed_at', 'val']);
  });

  test('provides previousValue and sparkline series for KPIs', () {
    final buf = AccumulateBuffer(maxPoints: 5);
    final t0 = DateTime.utc(2026, 12, 13, 12, 0, 0);

    buf.append(_oneRow(10, executedAt: t0));
    expect(buf.previousValueFor('connections'), isNull);
    expect(buf.latestValueFor('connections'), 10.0);
    expect(buf.sparklineFor('connections'), [10.0]);

    buf.append(_oneRow(15, executedAt: t0.add(const Duration(seconds: 5))));
    buf.append(_oneRow(20, executedAt: t0.add(const Duration(seconds: 10))));

    expect(buf.previousValueFor('connections'), 15.0);
    expect(buf.latestValueFor('connections'), 20.0);
    expect(buf.sparklineFor('connections'), [10.0, 15.0, 20.0]);

    final kpi = KpiData.fromProto(
      _oneRow(20, executedAt: t0.add(const Duration(seconds: 10))),
      pb.KpiChart(
        valueColumn: 'connections',
        showDelta: true,
        showSparkline: true,
      ),
      previousValue: buf.previousValueFor('connections'),
      accumulatedPoints: buf.sparklineFor('connections'),
    );
    expect(kpi.value, 20.0);
    expect(kpi.delta, 5.0);
    expect(kpi.sparkline, [10.0, 15.0, 20.0]);
  });

  test('resize evicts oldest entries and clear empties buffer', () {
    final buf = AccumulateBuffer(maxPoints: 5);
    final t0 = DateTime.utc(2026, 12, 13, 12, 0, 0);
    for (var i = 1; i <= 5; i++) {
      buf.append(
        _oneRow(i.toDouble(), executedAt: t0.add(Duration(seconds: i))),
      );
    }

    buf.resize(2);
    expect(buf.capacity, 2);
    expect(buf.sparklineFor('connections'), [4.0, 5.0]);

    buf.clear();
    expect(buf.isEmpty, isTrue);
    expect(buf.toChartData().rows, isEmpty);
  });

  test('refuses a multi-row result instead of keeping the first row', () {
    final buf = AccumulateBuffer();
    final twoRows = _oneRow(1)
      ..rows.add(q.Row(values: [q.Value(doubleValue: 2)]));
    expect(
      () => buf.append(twoRows),
      throwsA(
        isA<DashboardFailure>().having(
          (f) => f.kind,
          'kind',
          DashboardErrorKind.invalid,
        ),
      ),
    );
    expect(buf.isEmpty, isTrue);
  });
}
