import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/dashboard/application/dashboard_controller.dart';
import 'package:queravue/features/dashboard/application/dashboard_tab_opener.dart';
import 'package:queravue/features/dashboard/application/refresh_scheduler.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/workspace/application/tab_files.dart';
import 'package:queravue/features/workspace/data/workspace_repository.dart';
import 'package:queravue/features/workspace/domain/workspace_models.dart';

import 'rss_report.dart';

const _settle = Duration(seconds: 10);
const _table = 'qv_perf_events';
const _connection = 'Release dashboard perf';
const _path = 'perf/twelve-tiles.qvdash.json';
const _opens = 5;

String _env(String key, String fallback) =>
    Platform.environment[key] ?? fallback;

int _watchSeconds() =>
    int.tryParse(_env('QUERAVUE_DASHBOARD_PERF_SECONDS', '600')) ?? 600;

String _mib(int kib) => (kib / 1024).toStringAsFixed(1);

double _percentile(List<double> sorted, double p) =>
    sorted.isEmpty ? 0 : sorted[((sorted.length - 1) * p).round()];

/// Least-squares slope of [kib] samples taken once a minute, in MiB per minute.
double _slopeMiBPerMinute(List<int> kib) {
  final n = kib.length;
  if (n < 2) return 0;
  final meanX = (n - 1) / 2;
  final meanY = kib.reduce((a, b) => a + b) / n;
  var num = 0.0, den = 0.0;
  for (var i = 0; i < n; i++) {
    num += (i - meanX) * (kib[i] - meanY);
    den += (i - meanX) * (i - meanX);
  }
  return num / den / 1024;
}

/// The plan's 12 tiles: 5 line, 3 bar, 2 KPI, 1 pie, 1 table.
List<DashboardTile> _tiles() {
  DashboardTile tile(String id, TileChartSpec chart, String sql, int i) =>
      DashboardTile(
        id: id,
        title: id,
        source: TileSource(
          connection: _connection,
          query: InlineQuerySource(sql),
        ),
        chart: chart,
        layout: TileLayout(x: (i % 4) * 3, y: (i ~/ 4) * 3, w: 3, h: 3),
      );
  return [
    for (var k = 0; k < 5; k++)
      tile(
        'line-$k',
        LineChartSpec(xColumn: 't', yColumns: ['n']),
        "select date_trunc('minute', ts) as t, count(*) as n from $_table "
            "where kind = 'k$k' group by 1 order by 1",
        k,
      ),
    for (var k = 0; k < 3; k++)
      tile(
        'bar-$k',
        BarChartSpec(categoryColumn: 'kind', valueColumns: ['total']),
        'select kind, sum(value) as total from $_table '
            'where id % ${k + 2} = 0 group by kind order by kind',
        5 + k,
      ),
    tile(
      'kpi-count',
      KpiChartSpec(valueColumn: 'n', showDelta: true),
      'select count(*) as n from $_table',
      8,
    ),
    tile(
      'kpi-avg',
      KpiChartSpec(valueColumn: 'v', showSparkline: true),
      'select avg(value) as v from $_table',
      9,
    ),
    tile(
      'pie',
      const PieChartSpec(labelColumn: 'kind', valueColumn: 'n'),
      'select kind, count(*) as n from $_table group by kind order by kind',
      10,
    ),
    tile(
      'table',
      TableChartSpec.withColumns(['id', 'ts', 'kind', 'value']),
      'select id, ts, kind, value from $_table order by id desc limit 500',
      11,
    ),
  ];
}

class DashboardMemoryScenario {
  DashboardMemoryScenario(this.container, this.report, this.output);

  final ProviderContainer container;
  final RssReport report;
  final IOSink output;

  Future<void> run() async {
    await _until(
      'core connection',
      () => container.read(coreStatusProvider) is CoreConnected,
    );
    await report.checkpointsHeader();
    await report.idleUntil(const Duration(seconds: 30));
    await report.checkpoint('idle 30 s after launch');

    final profile = await _createProfile();
    try {
      final session = await container
          .read(connectionSessionProvider(profile.id).notifier)
          .connect();
      if (session == null) throw StateError('could not connect to PostgreSQL');
      await _seed(session.id);
      final root =
          (await container.read(workspaceRepositoryProvider).roots()).first;
      await report.checkpoint(
        'connection open, no dashboard (baseline)',
        after: _settle,
      );
      final baselineApp = await residentKiB(pid);
      final baselineCore = await residentKiB(report.corePid);

      final created = await createEmptyDashboard(
        container.read,
        rootId: root.id,
        path: _path,
      );
      final openTab = _tabOf(created);
      final controller = container.read(
        dashboardControllerProvider(openTab).notifier,
      )..setRefreshInterval(5);
      for (final t in _tiles()) {
        controller.addTile(t);
      }
      await controller.save();
      _keepFocused(openTab);
      await _until('first draw', () => _allDrawn(openTab));
      await report.checkpoint('12-tile dashboard open', after: _settle);

      final frames = <FrameTiming>[];
      void onTimings(List<FrameTiming> t) => frames.addAll(t);
      SchedulerBinding.instance.addTimingsCallback(onTimings);
      final appByMinute = <int>[];
      final coreByMinute = <int>[];
      var appPeak = baselineApp;
      var corePeak = baselineCore;
      final duration = Duration(seconds: _watchSeconds());
      await report.peakDuring(
        '12 tiles at 5 s (${duration.inSeconds} s)',
        () async {
          final endAt = DateTime.now().add(duration);
          var nextMinute = DateTime.now().add(const Duration(minutes: 1));
          var minute = 1;
          while (DateTime.now().isBefore(endAt)) {
            await Future<void>.delayed(const Duration(seconds: 1));
            _keepFocused(openTab);
            appPeak = math.max(appPeak, await residentKiB(pid));
            corePeak = math.max(corePeak, await residentKiB(report.corePid));
            if (!DateTime.now().isBefore(nextMinute)) {
              appByMinute.add(await residentKiB(pid));
              coreByMinute.add(await residentKiB(report.corePid));
              await report.checkpoint('open ${minute}m');
              minute++;
              nextMinute = nextMinute.add(const Duration(minutes: 1));
            }
          }
        },
      );
      SchedulerBinding.instance.removeTimingsCallback(onTimings);
      final runs = _tilesRunSince(
        openTab,
        DateTime.now().toUtc().subtract(const Duration(seconds: 10)),
      );
      container.read(editorTabsProvider.notifier).close(openTab);
      await Future<void>.delayed(const Duration(seconds: 3));

      final openMs = <double>[];
      final afterQueriesMs = <double>[];
      for (var i = 0; i < _opens; i++) {
        final (total, afterQueries, id) = await _timedOpen(root.id);
        openMs.add(total);
        afterQueriesMs.add(afterQueries);
        container.read(editorTabsProvider.notifier).close(id);
        await Future<void>.delayed(const Duration(seconds: 3));
      }

      await container
          .read(connectionSessionProvider(profile.id).notifier)
          .disconnect();
      await report.checkpoint('closed and disconnected', after: _settle);
      await report.finish();

      final afterTwo = appByMinute.length > 2 ? 2 : 0;
      final steadyApp = appByMinute.sublist(afterTwo);
      _writeSummary(
        openMs: openMs,
        afterQueriesMs: afterQueriesMs,
        frames: frames,
        tileRuns: runs,
        appGrowthKiB: appPeak - baselineApp,
        appSteadyGrowthKiB: steadyApp.isEmpty
            ? 0
            : steadyApp.reduce(math.max) - baselineApp,
        coreGrowthKiB: corePeak - baselineCore,
        appSlope: _slopeMiBPerMinute(steadyApp),
        coreSlope: _slopeMiBPerMinute(coreByMinute.sublist(afterTwo)),
      );
    } finally {
      await container.read(connectionsRepositoryProvider).delete(profile.id);
    }
  }

  // A script-launched window is never frontmost, and an unfocused window
  // pauses refresh by design; the run measures refresh, not focus handling.
  void _keepFocused(String tabId) => container
      .read(refreshSchedulerProvider(tabId).notifier)
      .scheduler
      .setWindowFocused(true);

  int _tilesRunSince(String tabId, DateTime since) => container
      .read(refreshSchedulerProvider(tabId))
      .tiles
      .values
      .where((t) => t.lastRunAt?.isAfter(since) ?? false)
      .length;

  void _writeSummary({
    required List<double> openMs,
    required List<double> afterQueriesMs,
    required List<FrameTiming> frames,
    required int tileRuns,
    required int appGrowthKiB,
    required int appSteadyGrowthKiB,
    required int coreGrowthKiB,
    required double appSlope,
    required double coreSlope,
  }) {
    double ms(Duration d) => d.inMicroseconds / 1000;
    final total = [for (final f in frames) ms(f.totalSpan)]..sort();
    final build = [for (final f in frames) ms(f.buildDuration)]..sort();
    final raster = [for (final f in frames) ms(f.rasterDuration)]..sort();
    final open = [...openMs]..sort();
    final drawn = [...afterQueriesMs]..sort();
    String f1(double v) => v.toStringAsFixed(1);
    output
      ..writeln()
      ..writeln('| Measure | Value |')
      ..writeln('|---|---:|')
      ..writeln('| App RSS peak over baseline MiB | ${_mib(appGrowthKiB)} |')
      ..writeln(
        '| App RSS from minute 2 on, highest minute sample over baseline MiB | ${_mib(appSteadyGrowthKiB)} |',
      )
      ..writeln('| Core RSS peak over baseline MiB | ${_mib(coreGrowthKiB)} |')
      ..writeln(
        '| App RSS slope after minute 2, MiB/min | ${appSlope.toStringAsFixed(2)} |',
      )
      ..writeln(
        '| Core RSS slope after minute 2, MiB/min | ${coreSlope.toStringAsFixed(2)} |',
      )
      ..writeln('| Frames | ${frames.length} |')
      ..writeln(
        '| Frame total span p50 / p95 / max ms | ${f1(_percentile(total, .5))} / ${f1(_percentile(total, .95))} / ${f1(total.lastOrNull ?? 0)} |',
      )
      ..writeln('| Frame build p95 ms | ${f1(_percentile(build, .95))} |')
      ..writeln('| Frame raster p95 ms | ${f1(_percentile(raster, .95))} |')
      ..writeln(
        '| Open to all drawn, median of $_opens, ms | ${f1(_percentile(open, .5))} (${open.map(f1).join(', ')}) |',
      )
      ..writeln(
        '| Last query returned to all drawn, median, ms | ${f1(_percentile(drawn, .5))} (${drawn.map(f1).join(', ')}) |',
      )
      ..writeln(
        '| Tiles that ran in the last 10 s of the window | $tileRuns of 12 |',
      );
  }

  /// Opens the dashboard file; returns ms from open to the first frame that
  /// shows every tile, and from the last tile query's reply to that frame.
  Future<(double, double, String)> _timedOpen(String rootId) async {
    final clock = Stopwatch()..start();
    final opened = await container
        .read(fileOpenerProvider)
        .open(FilePath(rootId, _path));
    final tabId = _tabOf(opened);
    _keepFocused(tabId);
    final allReturned = Completer<double>();
    final sub = container.listen(refreshSchedulerProvider(tabId), (_, _) {
      if (!allReturned.isCompleted && _allDrawn(tabId)) {
        allReturned.complete(clock.elapsedMicroseconds / 1000);
      }
    }, fireImmediately: true);
    final returnedAt = await allReturned.future.timeout(
      const Duration(seconds: 30),
    );
    sub.close();
    await WidgetsBinding.instance.endOfFrame;
    final drawnAt = clock.elapsedMicroseconds / 1000;
    return (drawnAt, drawnAt - returnedAt, tabId);
  }

  bool _allDrawn(String tabId) {
    final state = container.read(refreshSchedulerProvider(tabId));
    return _tiles().every((t) {
      final s = state.stateFor(t.id);
      return s.hasData && !s.hasError;
    });
  }

  String _tabOf(OpenOutcome outcome) => switch (outcome) {
    Opened(:final tabId) => tabId,
    OpenFailed(:final message) => throw StateError(message),
  };

  Future<void> _seed(String sessionId) async {
    for (final sql in [
      'drop table if exists $_table',
      'create table $_table (id bigint primary key, ts timestamptz not null, '
          'kind text not null, value double precision not null)',
      'insert into $_table '
          "select g, timestamptz '2026-12-01 00:00:00+00' + g * interval '864 milliseconds', "
          "'k' || (g % 10), (g % 997) / 7.0 from generate_series(1, 100000) g",
      'analyze $_table',
    ]) {
      final events = await container
          .read(queryRepositoryProvider)
          .execute(ExecuteRequest(sessionId: sessionId, text: sql))
          .toList();
      final error = events.whereType<ErrorEvent>().firstOrNull;
      if (error != null) throw StateError('$sql: $error');
    }
  }

  Future<ConnectionProfile> _createProfile() async {
    final profile = await container
        .read(connectionsRepositoryProvider)
        .create(
          ConnectionProfile(
            name: _connection,
            engineId: 'postgres',
            params: {
              'host': _env('PG_HOST', '127.0.0.1'),
              'port': _env('PG_PORT', '5432'),
              'database': _env('PG_DB', 'queravue'),
              'user': _env('PG_USER', 'queravue'),
              'sslmode': 'disable',
            },
          ),
          password: _env('PG_PASSWORD', 'queravue'),
        );
    await container.read(connectionsControllerProvider.notifier).reload();
    container.read(selectedConnectionProvider.notifier).select(profile.id);
    return profile;
  }

  Future<void> _until(String what, bool Function() done) async {
    final deadline = DateTime.now().add(const Duration(minutes: 2));
    while (!done()) {
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException('timed out waiting for $what');
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}
