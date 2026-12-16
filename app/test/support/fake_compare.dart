import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/compare/application/compare_actions.dart';
import 'package:queravue/features/compare/data/compare_repository.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';
import 'package:queravue/features/compare/domain/data_compare_models.dart';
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
  String possibleRenameWith = '',
  String column = '',
  bool dropsColumn = false,
}) => SchemaChangeRow(
  id: id,
  table: table,
  summary: summary ?? 'Change $id',
  risk: risk,
  dependsOn: dependsOn,
  breaksViews: breaksViews,
  reason: reason,
  possibleRenameWith: possibleRenameWith,
  column: column,
  dropsColumn: dropsColumn,
);

class ApplyCall {
  ApplyCall(this.ids, this.confirmed, this.acknowledged);

  final Set<String> ids;
  final bool confirmed;
  final Set<String> acknowledged;
}

class StartDataCall {
  StartDataCall(this.source, this.target, this.pairs);

  final CompareSideRef source;
  final CompareSideRef target;
  final List<TablePairConfig> pairs;
}

class ListRowsCall {
  ListRowsCall(
    this.diffId,
    this.pair,
    this.kind,
    this.keyFilter,
    this.pageToken,
  );

  final String diffId;
  final int pair;
  final DiffRowKind kind;
  final DiffRowKey? keyFilter;
  final String pageToken;
}

class BuildSyncCall {
  BuildSyncCall(this.selections, this.direction, this.includeDeletes);

  final List<SyncSelectionSpec> selections;
  final SyncDirection direction;
  final bool includeDeletes;
}

class ApplySyncCall {
  ApplySyncCall(
    this.selections,
    this.direction,
    this.dryRun,
    this.includeDeletes,
    this.confirmed,
  );

  final List<SyncSelectionSpec> selections;
  final SyncDirection direction;
  final bool dryRun;
  final bool includeDeletes;
  final bool confirmed;
}

/// Run n returns `runs[n]`, or no changes once the list is used up.
class FakeCompareRepository implements CompareRepository {
  FakeCompareRepository({
    List<List<SchemaChangeRow>>? runs,
    this.proposedPairs = const [],
    this.proposedRefused = const [],
    this.dataRuns = const [],
    this.diffRowsByPair = const {},
    this.rowPairsByKey = const {},
    this.virtualRowCount = 0,
  }) : runs = runs ?? [[]];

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

  List<TablePairConfig> proposedPairs;
  List<CompareFailure> proposedRefused;
  Object? proposeError;
  Object? dataDiffError;
  Object? scriptError;
  Object? applySyncError;
  bool refuseTargetToSource = false;
  Completer<void>? holdDataDiff;
  Completer<void>? holdApplySync;
  List<List<PairCountsModel>> dataRuns;
  Map<int, List<DiffRowRefModel>> diffRowsByPair;
  Map<String, RowPairData> rowPairsByKey;
  int virtualRowCount;
  List<DiffRowKey> conflictKeys = const [];
  DateTime readAt = DateTime.utc(2026, 12, 8, 14, 35);
  int _dataRunIndex = 0;
  Future<DiffRowsPage> Function(ListRowsCall call)? onListDiffRows;
  Future<List<RowPairData>> Function(int pair, List<DiffRowKey> keys)?
  onGetRowPairs;

  final proposeCalls = <(CompareSideRef, CompareSideRef)>[];
  final startDataCalls = <StartDataCall>[];
  final listRowsCalls = <ListRowsCall>[];
  final getRowPairsCalls = <(String, int, List<DiffRowKey>)>[];
  final buildSyncCalls = <BuildSyncCall>[];
  final applySyncCalls = <ApplySyncCall>[];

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

  @override
  Future<ProposedPairsResult> proposePairs(
    CompareSideRef source,
    CompareSideRef target,
  ) async {
    proposeCalls.add((source, target));
    if (proposeError != null) throw proposeError!;
    return ProposedPairsResult(pairs: proposedPairs, refused: proposedRefused);
  }

  @override
  Stream<DataDiffEvent> startDataDiff(
    CompareSideRef source,
    CompareSideRef target,
    List<TablePairConfig> pairs, {
    DataDiffOptionsModel options = const DataDiffOptionsModel(),
  }) async* {
    startDataCalls.add(StartDataCall(source, target, pairs));
    final runIdx = _dataRunIndex++;
    for (var i = 0; i < pairs.length; i++) {
      yield DataDiffProgressEvent(i, 50, 50);
    }
    if (holdDataDiff != null) await holdDataDiff!.future;
    if (dataDiffError != null) throw dataDiffError!;
    final counts = runIdx < dataRuns.length
        ? dataRuns[runIdx]
        : [
            for (var i = 0; i < pairs.length; i++)
              if (virtualRowCount > 0)
                PairCountsModel(
                  pair: i,
                  changed: virtualRowCount,
                  columnsCompared: 3,
                  columnsTotal: 3,
                )
              else
                PairCountsModel(pair: i, columnsCompared: 3, columnsTotal: 3),
          ];
    for (final c in counts) {
      yield DataDiffPairDoneEvent(c);
    }
    yield DataDiffDoneEvent('dd$runIdx', readAt);
  }

  @override
  Future<DiffRowsPage> listDiffRows(
    String diffId, {
    required int pair,
    DiffRowKind kind = DiffRowKind.any,
    DiffRowKey? keyFilter,
    String pageToken = '',
    int pageSize = 100,
  }) async {
    final call = ListRowsCall(diffId, pair, kind, keyFilter, pageToken);
    listRowsCalls.add(call);
    if (onListDiffRows != null) return onListDiffRows!(call);
    if (virtualRowCount > 0) {
      final offset = int.tryParse(pageToken) ?? 0;
      if (keyFilter != null) {
        return DiffRowsPage(
          rows: [
            DiffRowRefModel(
              key: keyFilter,
              kind: kind == DiffRowKind.any ? DiffRowKind.changed : kind,
            ),
          ],
        );
      }
      final end = (offset + pageSize).clamp(0, virtualRowCount);
      final rows = [
        for (var i = offset; i < end; i++)
          DiffRowRefModel(
            key: DiffRowKey(['$i']),
            kind: switch (i % 3) {
              0 => DiffRowKind.onlySource,
              1 => DiffRowKind.onlyTarget,
              _ => DiffRowKind.changed,
            },
          ),
      ].where((r) => kind == DiffRowKind.any || r.kind == kind).toList();
      final next = end < virtualRowCount ? '$end' : '';
      return DiffRowsPage(rows: rows, nextPageToken: next);
    }
    final all = diffRowsByPair[pair] ?? const [];
    final filtered = [
      for (final r in all)
        if ((kind == DiffRowKind.any || r.kind == kind) &&
            (keyFilter == null || r.key == keyFilter))
          r,
    ];
    final offset = int.tryParse(pageToken) ?? 0;
    final end = (offset + pageSize).clamp(0, filtered.length);
    final next = end < filtered.length ? '$end' : '';
    return DiffRowsPage(
      rows: filtered.sublist(offset, end),
      nextPageToken: next,
    );
  }

  @override
  Future<List<RowPairData>> getRowPairs(
    String diffId, {
    required int pair,
    required List<DiffRowKey> keys,
  }) async {
    getRowPairsCalls.add((diffId, pair, keys));
    if (onGetRowPairs != null) return onGetRowPairs!(pair, keys);
    return [
      for (final k in keys)
        rowPairsByKey[k.canonical] ??
            RowPairData(
              key: k,
              source: RowSideData(
                present: true,
                columns: const ['id', 'name', 'status'],
                values: [k.displayLabel, 'src_${k.displayLabel}', 'active'],
                differingColumns: const {'name'},
              ),
              target: RowSideData(
                present: true,
                columns: const ['id', 'name', 'status'],
                values: [k.displayLabel, 'dst_${k.displayLabel}', 'active'],
                differingColumns: const {'name'},
              ),
            ),
    ];
  }

  @override
  Future<SyncScriptPreview> buildSyncScript(
    String diffId, {
    required List<SyncSelectionSpec> selections,
    SyncDirection direction = SyncDirection.sourceToTarget,
    required bool includeDeletes,
  }) async {
    buildSyncCalls.add(BuildSyncCall(selections, direction, includeDeletes));
    if (refuseTargetToSource && direction == SyncDirection.targetToSource) {
      throw const CompareFailure(
        CompareErrorKind.unsupported,
        'Target to source direction is not supported for this engine pair',
      );
    }
    if (scriptError != null) throw scriptError!;
    return SyncScriptPreview(
      script:
          '-- Sync script (${direction.name}, deletes=$includeDeletes)\n'
          'UPDATE orders SET status = \'shipped\' WHERE id = 1;',
      readAt: readAt,
      counts: const PairCountsModel(
        pair: 0,
        onlySource: 1,
        changed: 1,
        onlyTarget: 1,
      ),
    );
  }

  @override
  Stream<ApplySyncEvent> applySync(
    String diffId, {
    required List<SyncSelectionSpec> selections,
    SyncDirection direction = SyncDirection.sourceToTarget,
    required bool dryRun,
    required bool includeDeletes,
    required bool confirmed,
    int batchSize = 0,
  }) async* {
    applySyncCalls.add(
      ApplySyncCall(selections, direction, dryRun, includeDeletes, confirmed),
    );
    if (refuseTargetToSource && direction == SyncDirection.targetToSource) {
      throw const CompareFailure(
        CompareErrorKind.unsupported,
        'Target to source direction is not supported for this engine pair',
      );
    }
    yield const ApplySyncProgressEvent(1, 2);
    if (holdApplySync != null) await holdApplySync!.future;
    if (applySyncError != null) throw applySyncError!;
    yield ApplySyncDoneEvent(
      ApplySyncOutcome(
        inserted: 1,
        updated: 1,
        deleted: includeDeletes ? 1 : 0,
        conflicts: conflictKeys.length,
        conflictKeys: conflictKeys,
      ),
    );
  }
}

/// The id the editor tabs give the first tab.
const compareTabId = 'tab-1';

class CompareHarness {
  CompareHarness({
    FakeCompareRepository? repo,
    this.production = false,
    this.extraOverrides,
  }) : repo = repo ?? FakeCompareRepository();

  final List<Override> Function()? extraOverrides;

  final FakeCompareRepository repo;
  final bool production;
  late ProviderContainer container;

  List<Override> get overrides => [
    if (extraOverrides == null) ...[
      compareRepositoryProvider.overrideWithValue(repo),
      coreStatusProvider.overrideWith(TaskStatusStub.new),
      connectionsRepositoryProvider.overrideWithValue(
        fakeConnections(production: production),
      ),
      coreReadyProvider.overrideWithValue(true),
    ],
  ];

  ProviderContainer makeContainer({
    Set<String> capabilities = const {'compare_schema', 'compare_data'},
  }) {
    final extra = extraOverrides?.call() ?? const <Override>[];
    TaskStatusStub.initial = connectedWith(capabilities);
    container = ProviderContainer(overrides: [...overrides, ...extra]);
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
