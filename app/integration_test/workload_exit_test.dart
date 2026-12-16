import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/app.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/core_client/gen/queravue/v1/explain.pb.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/explain/application/plan_controller.dart';
import 'package:queravue/features/monitor/application/monitor_capabilities.dart';
import 'package:queravue/features/monitor/application/slow_queries_controller.dart';
import 'package:queravue/features/monitor/domain/monitor_models.dart';

import 'support/settle.dart';

const _topSlowQueries = 5;
const _findWithin = Duration(seconds: 60);

String _env(String key, String fallback) =>
    Platform.environment[key] ?? fallback;

final _repoRoot = Directory.current.parent.path;

class _Planted {
  _Planted(this.name, Map<String, dynamic> json)
    : match = (json['match'] as String).toLowerCase(),
      culprit = json['culprit'] as String,
      finding = json['finding'] as String?;

  final String name;
  final String match;
  final String culprit;
  final String? finding;

  bool matches(SlowQueryEntry query) {
    for (final text in [query.sample, query.text]) {
      if (text.split(RegExp(r'\s+')).join(' ').toLowerCase().contains(match)) {
        return true;
      }
    }
    return false;
  }
}

List<_Planted> _planted(String workloadEngine) {
  final all = jsonDecode(
    File('$_repoRoot/dev/workload/planted.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final queries = all[workloadEngine] as Map<String, dynamic>;
  return [
    for (final entry in queries.entries)
      _Planted(entry.key, entry.value as Map<String, dynamic>),
  ];
}

Future<bool> _reachable(String host, int port) async {
  try {
    final socket = await Socket.connect(
      host,
      port,
      timeout: const Duration(seconds: 2),
    );
    socket.destroy();
    return true;
  } on Object {
    return false;
  }
}

Future<String> _prepareWorkload(Directory tmp, String engine) async {
  final binary = '${tmp.path}/workload';
  final build = await Process.run('go', [
    'build',
    '-o',
    binary,
    '.',
  ], workingDirectory: '$_repoRoot/dev/workload');
  expect(build.exitCode, 0, reason: '${build.stderr}');
  final prepared = await Process.run(binary, [
    '-engine',
    engine,
    '-setup-only',
  ]);
  expect(prepared.exitCode, 0, reason: '${prepared.stderr}');
  return binary;
}

Future<Process> _startWorkload(String binary, String engine) =>
    Process.start(binary, ['-engine', engine, '-reset-stats=false']);

Future<void> _stopWorkload(Process workload) async {
  workload.kill(ProcessSignal.sigint);
  final code = await workload.exitCode.timeout(
    const Duration(seconds: 20),
    onTimeout: () {
      workload.kill(ProcessSignal.sigkill);
      return -1;
    },
  );
  expect(code, 0, reason: 'workload stops cleanly on Ctrl-C');
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final engine in ['postgres', 'mongo']) {
    testWidgets(
      'finds and explains the planted slow queries on $engine',
      timeout: const Timeout(Duration(minutes: 6)),
      (tester) async {
        final mongo = engine == 'mongo';
        final host = _env(mongo ? 'MONGO_HOST' : 'PG_HOST', '127.0.0.1');
        final port = _env(
          mongo ? 'MONGO_PORT' : 'PG_PORT',
          mongo ? '27017' : '5432',
        );
        if (!(await tester.runAsync(
          () => _reachable(host, int.parse(port)),
        ))!) {
          markTestSkipped('$engine is not reachable at $host:$port');
          return;
        }
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final planted = _planted(engine);
        final tmp = Directory.systemTemp.createTempSync('qv_workload_e2e');
        addTearDown(() => tmp.deleteSync(recursive: true));
        final container = ProviderContainer();
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const QueravueApp(),
          ),
        );
        await pumpUntilServer(
          tester,
          'core connected',
          () async => container.read(coreStatusProvider) is CoreConnected,
        );
        await container.read(connectionsControllerProvider.future);
        final connections = container.read(connectionsRepositoryProvider);
        final saved = await connections.create(
          ConnectionProfile(
            name: 'e2e workload $engine',
            engineId: mongo ? 'mongodb' : 'postgres',
            params: mongo
                ? {
                    'hosts': '$host:$port',
                    'replica_set': 'rs0',
                    'database': 'workload',
                  }
                : {
                    'host': host,
                    'port': port,
                    'database': _env('PG_DB', 'queravue'),
                    'user': _env('PG_USER', 'queravue'),
                    'sslmode': 'disable',
                  },
          ),
          password: mongo ? null : _env('PG_PASSWORD', 'queravue'),
        );
        addTearDown(() => connections.delete(saved.id));
        await container.read(connectionsControllerProvider.notifier).reload();
        container.read(selectedConnectionProvider.notifier).select(saved.id);
        final session = await tester.runAsync(
          () => container
              .read(connectionSessionProvider(saved.id).notifier)
              .connect(),
        );
        expect(session, isNotNull);

        final binary = (await tester.runAsync(
          () => _prepareWorkload(tmp, engine),
        ))!;
        final started = DateTime.now();
        final workload = (await tester.runAsync(
          () => _startWorkload(binary, engine),
        ))!;
        addTearDown(() => workload.kill(ProcessSignal.sigkill));
        unawaited(workload.stdout.drain<void>());
        unawaited(workload.stderr.drain<void>());

        final monitor = container
            .read(editorTabsProvider.notifier)
            .openMonitor(saved.id);
        final key = (tabId: monitor.id, connectionId: saved.id);
        container
            .read(monitorSectionProvider(key).notifier)
            .select(MonitorSection.slowQueries);
        await settle(tester);

        List<SlowQueryEntry> top() => container
            .read(slowQueriesControllerProvider(key))
            .queries
            .take(_topSlowQueries)
            .toList();
        final deadline = started.add(_findWithin);
        while (!planted.every((p) => top().any(p.matches))) {
          if (DateTime.now().isAfter(deadline)) {
            fail(
              'planted queries missing from the top $_topSlowQueries after '
              '${_findWithin.inSeconds} s: '
              '${top().map((q) => q.displayText).toList()}',
            );
          }
          await tester.runAsync(
            () => container
                .read(slowQueriesControllerProvider(key).notifier)
                .refresh(),
          );
          await tester.pump(const Duration(seconds: 2));
        }
        final found = DateTime.now().difference(started);
        debugPrint(
          'WORKLOAD $engine: planted queries in top 5 after ${found.inMilliseconds} ms',
        );
        await settle(tester);

        for (final query in planted) {
          container.read(editorTabsProvider.notifier).select(monitor.id);
          await settle(tester);
          final index = top().indexWhere(query.matches);
          expect(index, isNonNegative, reason: query.name);
          final shownText = top()[index].displayText;
          await tester.tap(find.byKey(Key('slow-query-explain-$index')));
          await tester.pump();
          final tab = container.read(editorTabsProvider).activeFor(saved.id)!;
          expect(tab.isPlan, isTrue, reason: '${query.name}: $shownText');
          final provider = planControllerProvider(tab.id);
          await pumpUntilServer(
            tester,
            '${query.name} estimate',
            () async => !container.read(provider).busy,
          );
          await tester.tap(find.text('Analyze'));
          await pumpUntilServer(
            tester,
            '${query.name} analyze',
            () async => !container.read(provider).busy,
            timeout: const Duration(minutes: 1),
          );
          final state = container.read(provider);
          expect(state.problem, isNull, reason: query.name);
          expect(state.plan?.plan.mode, explainAnalyze);
          _expectCulprit(query, state.plan!.plan);
        }

        await tester.runAsync(() => _stopWorkload(workload));
      },
    );
  }
}

void _expectCulprit(_Planted query, Plan plan) {
  final hottest = plan.findings.firstWhere(
    (f) => f.kind == PlanFindingKind.PLAN_FINDING_KIND_HOTTEST_NODE,
    orElse: () => fail('${query.name}: no HOTTEST_NODE finding'),
  );
  PlanNode? find(PlanNode node) {
    if (node.id == hottest.nodeId) return node;
    for (final child in node.children) {
      final hit = find(child);
      if (hit != null) return hit;
    }
    return null;
  }

  final node = [
    find(plan.root),
    for (final shard in plan.shards) find(shard.root),
  ].nonNulls.first;
  expect(
    query.culprit.split('|'),
    contains(node.operation.name.replaceFirst('PLAN_OPERATION_', '')),
    reason: '${query.name}: hottest node ${node.label}',
  );
  final expected = query.finding;
  if (expected != null) {
    expect(
      plan.findings.map(
        (f) => f.kind.name.replaceFirst('PLAN_FINDING_KIND_', ''),
      ),
      contains(expected),
      reason: query.name,
    );
  }
}
