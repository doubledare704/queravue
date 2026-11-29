import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/monitor/application/metrics_controller.dart';

import 'rss_report.dart';

const _settle = Duration(seconds: 10);
const _maxAppGrowthKiB = 30 * 1024;

String _env(String key, String fallback) =>
    Platform.environment[key] ?? fallback;

int _watchSeconds() =>
    int.tryParse(_env('QUERAVUE_MONITOR_PERF_SECONDS', '600')) ?? 600;

class MonitorMemoryScenario {
  MonitorMemoryScenario(this.container, this.report);

  final ProviderContainer container;
  final RssReport report;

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
      await report.checkpoint('PostgreSQL connection open', after: _settle);

      final tab = container
          .read(editorTabsProvider.notifier)
          .openMonitor(profile.id);
      final metricsKey = (tabId: tab.id, connectionId: profile.id);
      await _until(
        'initial backfill',
        () => container
            .read(metricsControllerProvider(metricsKey))
            .samples
            .isNotEmpty,
      );
      await report.checkpoint('monitor dashboard open', after: _settle);

      final baselineKiB = await residentKiB(pid);
      var peakKiB = baselineKiB;
      final duration = Duration(seconds: _watchSeconds());
      final endAt = DateTime.now().add(duration);
      var nextCheckpoint = DateTime.now().add(const Duration(minutes: 1));
      var minute = 1;

      await report.peakDuring(
        'Monitor dashboard open (${duration.inSeconds}s)',
        () async {
          while (DateTime.now().isBefore(endAt)) {
            await Future<void>.delayed(const Duration(seconds: 1));
            peakKiB = math.max(peakKiB, await residentKiB(pid));
            if (!DateTime.now().isBefore(nextCheckpoint)) {
              await report.checkpoint('open ${minute}m');
              minute++;
              nextCheckpoint = nextCheckpoint.add(const Duration(minutes: 1));
            }
          }
        },
      );

      container.read(editorTabsProvider.notifier).close(tab.id);
      await container
          .read(connectionSessionProvider(profile.id).notifier)
          .disconnect();
      await report.checkpoint('closed and disconnected', after: _settle);

      final growthKiB = peakKiB - baselineKiB;
      if (growthKiB > _maxAppGrowthKiB) {
        throw StateError(
          'app RSS grew by ${(growthKiB / 1024).toStringAsFixed(1)} MiB '
          '(peak ${(peakKiB / 1024).toStringAsFixed(1)} MiB vs '
          'baseline ${(baselineKiB / 1024).toStringAsFixed(1)} MiB, limit 30 MiB)',
        );
      }
    } finally {
      await container.read(connectionsRepositoryProvider).delete(profile.id);
    }
    await report.finish();
  }

  Future<ConnectionProfile> _createProfile() async {
    final profile = await container
        .read(connectionsRepositoryProvider)
        .create(
          ConnectionProfile(
            name: 'Release monitor perf',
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
