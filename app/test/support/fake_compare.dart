import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/compare/application/compare_actions.dart';
import 'package:queravue/features/compare/data/compare_repository.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';
import 'package:queravue/features/compare/presentation/compare_tab_view.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/shared/actions/action_registry.dart';
import 'package:queravue/shared/actions/action_shortcuts.dart';

import 'fake_task_manager.dart' show TaskStatusStub, connectedWith;
import 'shell_workspace_fakes.dart';

SchemaChangeRow fakeChange(
  String id, {
  String table = 'orders',
  String? summary,
  ChangeRisk risk = ChangeRisk.safe,
  List<String> dependsOn = const [],
  List<String> breaksViews = const [],
  String reason = '',
}) => SchemaChangeRow(
  id: id,
  table: table,
  summary: summary ?? 'Change $id',
  risk: risk,
  dependsOn: dependsOn,
  breaksViews: breaksViews,
  reason: reason,
);

class ApplyCall {
  ApplyCall(this.ids, this.confirmed, this.acknowledged);

  final Set<String> ids;
  final bool confirmed;
  final Set<String> acknowledged;
}

/// Run n returns `runs[n]`, or no changes once the list is used up.
class FakeCompareRepository implements CompareRepository {
  FakeCompareRepository({List<List<SchemaChangeRow>>? runs})
    : runs = runs ?? [[]];

  final List<List<SchemaChangeRow>> runs;
  Completer<void>? hold;
  Object? startError;
  Object? applyError;
  Completer<void>? holdPreview;
  Completer<void>? holdApply;
  List<String> notMigrated = const [];
  bool omitSummary = false;
  MigrationOutcome? applyOutcome;
  bool transactional = true;
  final startCalls = <(CompareSideRef, CompareSideRef)>[];
  final previewCalls = <Set<String>>[];
  final applyCalls = <ApplyCall>[];
  final closed = <String>[];
  var _runs = 0;

  @override
  Stream<SchemaDiffEvent> startSchemaDiff(
    CompareSideRef source,
    CompareSideRef target,
  ) async* {
    startCalls.add((source, target));
    final index = _runs++;
    yield const SchemaDiffProgress('reading target catalog', 1, 2);
    if (hold != null) await hold!.future;
    if (startError != null) throw startError!;
    if (omitSummary) return;
    yield SchemaDiffFinished(
      SchemaDiffSummary(
        diffId: 'd$index',
        notMigrated: notMigrated,
        changeCount: index < runs.length ? runs[index].length : 0,
      ),
    );
  }

  @override
  Future<List<SchemaChangeRow>> loadChanges(String diffId) async {
    final index = int.parse(diffId.substring(1));
    return index < runs.length ? runs[index] : const [];
  }

  @override
  Future<MigrationPreview> buildMigration(
    String diffId,
    Set<String> changeIds,
  ) async {
    previewCalls.add(changeIds);
    if (holdPreview != null) await holdPreview!.future;
    return MigrationPreview(
      statements: [
        for (final id in changeIds.toList()..sort())
          MigrationStatement(
            sql: 'ALTER TABLE t /* $id */;',
            summary: id,
            destructive: id.startsWith('drop'),
          ),
      ],
      transactional: transactional,
    );
  }

  @override
  Future<MigrationOutcome> applyMigration(
    String diffId,
    Set<String> changeIds, {
    required bool confirmed,
    required Set<String> acknowledged,
  }) async {
    applyCalls.add(ApplyCall(changeIds, confirmed, acknowledged));
    if (holdApply != null) await holdApply!.future;
    if (applyError != null) throw applyError!;
    return applyOutcome ??
        MigrationOutcome(executed: changeIds.length, total: changeIds.length);
  }

  @override
  Future<void> closeDiff(String diffId) async => closed.add(diffId);
}

/// The id the editor tabs give the first tab.
const compareTabId = 'tab-1';

class CompareHarness {
  CompareHarness({FakeCompareRepository? repo, this.production = false})
    : repo = repo ?? FakeCompareRepository();

  final FakeCompareRepository repo;
  final bool production;
  late ProviderContainer container;

  List<Override> get overrides => [
    compareRepositoryProvider.overrideWithValue(repo),
    coreStatusProvider.overrideWith(TaskStatusStub.new),
    connectionsRepositoryProvider.overrideWithValue(
      fakeConnections(production: production),
    ),
    coreReadyProvider.overrideWithValue(true),
  ];

  ProviderContainer makeContainer({
    Set<String> capabilities = const {'compare_schema', 'compare_data'},
  }) {
    TaskStatusStub.initial = connectedWith(capabilities);
    container = ProviderContainer(overrides: overrides);
    addTearDown(container.dispose);
    return container;
  }

  Future<void> pump(
    WidgetTester tester, {
    Set<String> capabilities = const {'compare_schema', 'compare_data'},
    Size size = const Size(1400, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    makeContainer(capabilities: capabilities);
    final actions = compareActions();
    final registry = ActionRegistry(actions, const KeybindingOverrides());
    final enabledIds = Provider<Set<String>>(
      (ref) => {
        for (final a in actions)
          if (a.enabledWhen?.call(ref.watch) ?? true) a.id,
      },
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
          home: ActionShortcuts(
            registry: registry,
            enabledActionIds: enabledIds,
            child: Focus(
              autofocus: true,
              child: Scaffold(
                body: RepaintBoundary(
                  key: const Key('compare-golden'),
                  child: Consumer(
                    builder: (context, ref, _) =>
                        const CompareTabView(tabId: compareTabId),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    container.read(editorTabsProvider.notifier).openCompare('c1');
    container.read(selectedConnectionProvider.notifier).select('c1');
    await tester.pump();
  }
}
