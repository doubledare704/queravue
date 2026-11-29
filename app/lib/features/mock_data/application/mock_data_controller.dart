import 'dart:async';
import 'dart:math';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/schema.pb.dart' as schema_pb;
import '../../connections/application/connection_session.dart';
import '../../connections/application/connections_controller.dart';
import '../../documents/application/document_tab_controller.dart'
    show kCancelDelay;
import '../../editor/application/editor_tabs.dart';
import '../../schema/domain/schema_models.dart';
import '../data/mock_data_repository.dart';
import '../domain/mock_models.dart';
import '../domain/mock_rules.dart' as rules;
import '../domain/mock_spec_edit.dart' as edit;
import 'mock_data_support.dart';

const defaultMockRows = 1000;
const previewRowCount = 20;

typedef MockRunConfirm = Future<bool> Function(int totalRows);

enum MockPhase { loading, ready, failed, needsSession, unsupported }

class MockTargetRun {
  const MockTargetRun({
    required this.key,
    required this.label,
    required this.planned,
    this.rows = 0,
    this.rowsPerSecond = 0,
    this.done = false,
    this.elapsedMs = 0,
  });

  final String key;
  final String label;
  final int planned;
  final int rows;
  final double rowsPerSecond;
  final bool done;
  final int elapsedMs;

  MockTargetRun progressed(int rows, double rowsPerSecond) => MockTargetRun(
    key: key,
    label: label,
    planned: planned,
    rows: rows,
    rowsPerSecond: rowsPerSecond,
  );

  MockTargetRun finished(int rows, int elapsedMs) => MockTargetRun(
    key: key,
    label: label,
    planned: planned,
    rows: rows,
    done: true,
    elapsedMs: elapsedMs,
  );
}

class MockRunState {
  const MockRunState({
    required this.targets,
    this.running = true,
    this.canCancel = false,
    this.canceled = false,
    this.summary,
    this.failure,
  });

  final List<MockTargetRun> targets;
  final bool running;
  final bool canCancel;
  final bool canceled;
  final MockSummaryEvent? summary;
  final MockFailure? failure;

  int get committedRows => targets.fold(0, (sum, t) => sum + t.rows);
  bool get succeeded => !running && !canceled && failure == null;

  MockRunState copyWith({
    List<MockTargetRun>? targets,
    bool? running,
    bool? canCancel,
    bool? canceled,
    MockSummaryEvent? summary,
    MockFailure? failure,
  }) => MockRunState(
    targets: targets ?? this.targets,
    running: running ?? this.running,
    canCancel: canCancel ?? this.canCancel,
    canceled: canceled ?? this.canceled,
    summary: summary ?? this.summary,
    failure: failure ?? this.failure,
  );
}

class MockDataState {
  MockDataState({
    this.phase = MockPhase.loading,
    this.error,
    pb.MockSpec? spec,
    this.suggestedCycles = const [],
    this.fakerKinds = const [],
    this.warnings = const [],
    this.selectedKey,
    this.selectedRule = 0,
    this.previews = const {},
    this.previewing = false,
    this.previewFailure,
    this.run,
    this.revision = 0,
  }) : spec = spec ?? pb.MockSpec();

  final MockPhase phase;
  final String? error;
  final pb.MockSpec spec;
  final List<pb.MockCycle> suggestedCycles;
  final List<String> fakerKinds;
  final List<String> warnings;
  final String? selectedKey;
  final int selectedRule;
  final Map<String, MockPreviewTable> previews;
  final bool previewing;
  final MockFailure? previewFailure;
  final MockRunState? run;

  /// Changes when the spec is replaced wholesale, so editors start afresh.
  final int revision;

  List<pb.MockCycle> get openCycles => edit.openCycles(spec, suggestedCycles);

  bool get running => run?.running ?? false;

  pb.MockTarget? get selectedTarget =>
      spec.targets.where((t) => targetKey(t.target) == selectedKey).firstOrNull;

  bool get canRun =>
      phase == MockPhase.ready &&
      !running &&
      edit.specProblem(spec) == null &&
      openCycles.isEmpty;

  MockDataState copyWith({
    MockPhase? phase,
    String? error,
    pb.MockSpec? spec,
    List<pb.MockCycle>? suggestedCycles,
    List<String>? fakerKinds,
    List<String>? warnings,
    String? selectedKey,
    int? selectedRule,
    Map<String, MockPreviewTable>? previews,
    bool? previewing,
    MockFailure? previewFailure,
    bool clearPreviewFailure = false,
    MockRunState? run,
    bool clearRun = false,
    bool newRevision = false,
  }) => MockDataState(
    phase: phase ?? this.phase,
    error: error ?? this.error,
    spec: spec ?? this.spec,
    suggestedCycles: suggestedCycles ?? this.suggestedCycles,
    fakerKinds: fakerKinds ?? this.fakerKinds,
    warnings: warnings ?? this.warnings,
    selectedKey: selectedKey ?? this.selectedKey,
    selectedRule: selectedRule ?? this.selectedRule,
    previews: previews ?? this.previews,
    previewing: previewing ?? this.previewing,
    previewFailure: clearPreviewFailure
        ? null
        : previewFailure ?? this.previewFailure,
    run: clearRun ? null : run ?? this.run,
    revision: newRevision ? revision + 1 : revision,
  );
}

final mockPreviewDebounceProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 400),
);

final mockSeedSourceProvider = Provider<Int64 Function()>((ref) {
  final random = Random.secure();
  return () =>
      (Int64(random.nextInt(1 << 32)) << 32) | Int64(random.nextInt(1 << 32));
});

typedef MockDataBinding = ({
  MockPhase phase,
  String connectionId,
  String sessionId,
  bool collections,
  List<TableRef> initialTargets,
});

MockDataBinding _unbound(MockPhase phase) => (
  phase: phase,
  connectionId: '',
  sessionId: '',
  collections: false,
  initialTargets: const [],
);

final mockDataBindingProvider = Provider.autoDispose
    .family<MockDataBinding, String>((ref, tabId) {
      final tab = ref.watch(
        editorTabsProvider.select(
          (tabs) =>
              tabs.tabs.where((t) => t.id == tabId && t.isMockData).firstOrNull,
        ),
      );
      if (tab == null) return _unbound(MockPhase.unsupported);
      final support = ref.watch(mockDataSupportProvider(tab.connectionId));
      if (!support.any) return _unbound(MockPhase.unsupported);
      final session = ref.watch(
        connectionSessionProvider(tab.connectionId).select((s) => s.session),
      );
      if (session == null) return _unbound(MockPhase.needsSession);
      return (
        phase: MockPhase.loading,
        connectionId: tab.connectionId,
        sessionId: session.id,
        collections: support.collections && !support.tables,
        initialTargets: tab.mockTargets,
      );
    });

final mockProductionProvider = Provider.autoDispose.family<bool, String>(
  (ref, connectionId) =>
      ref
          .watch(connectionsControllerProvider)
          .value
          ?.where((p) => p.id == connectionId)
          .firstOrNull
          ?.production ??
      false,
);

final mockConnectionNameProvider = Provider.autoDispose.family<String, String>(
  (ref, connectionId) =>
      ref
          .watch(connectionsControllerProvider)
          .value
          ?.where((p) => p.id == connectionId)
          .firstOrNull
          ?.name ??
      'this connection',
);

final mockDataControllerProvider = NotifierProvider.autoDispose
    .family<MockDataController, MockDataState, String>(MockDataController.new);

class MockDataController extends Notifier<MockDataState> {
  MockDataController(this.tabId);

  final String tabId;
  late MockDataRepository _repository;
  late MockDataBinding _binding;
  Timer? _previewTimer;
  Timer? _cancelTimer;
  StreamSubscription<MockRunEvent>? _runSubscription;
  Completer<void>? _runEnded;
  int _previewGeneration = 0;

  String get _sessionId => _binding.sessionId;
  bool get _collections => _binding.collections;

  @override
  MockDataState build() {
    _binding = ref.watch(mockDataBindingProvider(tabId));
    _repository = ref.watch(mockDataRepositoryProvider);
    ref.onDispose(() {
      _previewTimer?.cancel();
      _cancelTimer?.cancel();
      unawaited(_runSubscription?.cancel());
      _runSubscription = null;
    });
    if (_binding.phase != MockPhase.loading) {
      return MockDataState(phase: _binding.phase);
    }
    scheduleMicrotask(() {
      if (ref.mounted) unawaited(_suggest(_binding.initialTargets));
    });
    return MockDataState();
  }

  bool get _production =>
      ref.read(mockProductionProvider(_binding.connectionId));

  List<TableRef> get targetRefs => [
    for (final t in state.spec.targets) _tableRefOf(t.target),
  ];

  Future<void> addTargets(List<TableRef> added) =>
      _suggest({...targetRefs, ...added}.toList());

  Future<void> _suggest(List<TableRef> refs) async {
    if (refs.isEmpty) {
      state = state.copyWith(
        phase: MockPhase.ready,
        spec: state.spec.seed == Int64.ZERO
            ? (pb.MockSpec()..seed = ref.read(mockSeedSourceProvider)())
            : state.spec,
      );
      return;
    }
    try {
      final suggestion = await _repository.suggest(
        sessionId: _sessionId,
        tables: _collections ? const [] : refs,
        collections: _collections ? refs : const [],
        rows: defaultMockRows,
      );
      if (!ref.mounted) return;
      final spec = _merged(suggestion.spec);
      state = state.copyWith(
        phase: MockPhase.ready,
        spec: edit.orderByForeignKeys(spec),
        suggestedCycles: suggestion.cycles,
        fakerKinds: suggestion.fakerKinds,
        warnings: suggestion.warnings,
        selectedKey: state.selectedKey ?? targetKey(spec.targets.first.target),
        clearPreviewFailure: true,
      );
      _previewSoon(immediately: true);
    } on MockFailure catch (failure) {
      if (!ref.mounted) return;
      state = state.copyWith(phase: MockPhase.failed, error: failure.message);
    } on Object catch (error) {
      if (!ref.mounted) return;
      state = state.copyWith(phase: MockPhase.failed, error: '$error');
    }
  }

  pb.MockSpec _merged(pb.MockSpec suggested) {
    final known = {for (final t in state.spec.targets) targetKey(t.target): t};
    final merged = suggested.deepCopy()..targets.clear();
    for (final t in suggested.targets) {
      final old = known[targetKey(t.target)];
      merged.targets.add(old == null ? t : _withNewForeignKeys(old, t, known));
    }
    if (state.spec.targets.isNotEmpty) merged.seed = state.spec.seed;
    return merged;
  }

  /// [old] as the user left it, except that a column now referencing a table
  /// added since gets the suggested foreign key.
  pb.MockTarget _withNewForeignKeys(
    pb.MockTarget old,
    pb.MockTarget suggested,
    Map<String, pb.MockTarget> known,
  ) {
    final merged = old.deepCopy();
    for (final rule in suggested.rules) {
      if (!rule.hasForeignKey()) continue;
      final parentIsNew = !known.containsKey(
        tableRefKey(rule.foreignKey.parent),
      );
      final at = merged.rules.indexWhere(
        (r) => r.columnOrPath == rule.columnOrPath,
      );
      if (parentIsNew && at >= 0 && !merged.rules[at].hasForeignKey()) {
        merged.rules[at] = rule;
      }
    }
    return merged;
  }

  Future<void> loadSpec(pb.MockSpec saved) async {
    if (state.running) return;
    final refs = [for (final t in saved.targets) _tableRefOf(t.target)];
    try {
      final suggestion = await _repository.suggest(
        sessionId: _sessionId,
        tables: _collections ? const [] : refs,
        collections: _collections ? refs : const [],
        rows: 1,
      );
      if (!ref.mounted) return;
      state = state.copyWith(
        spec: edit.orderByForeignKeys(saved),
        suggestedCycles: suggestion.cycles,
        fakerKinds: suggestion.fakerKinds,
        warnings: suggestion.warnings,
        selectedKey: saved.targets.isEmpty
            ? null
            : targetKey(saved.targets.first.target),
        selectedRule: 0,
        phase: MockPhase.ready,
        clearPreviewFailure: true,
        clearRun: true,
        newRevision: true,
      );
      _previewSoon(immediately: true);
    } on MockFailure catch (failure) {
      if (!ref.mounted) return;
      state = state.copyWith(error: failure.message, phase: MockPhase.failed);
    }
  }

  void selectTarget(String key) {
    state = state.copyWith(selectedKey: key, selectedRule: 0);
  }

  void selectRule(int index) => state = state.copyWith(selectedRule: index);

  void setRows(String key, int rows) =>
      _edit(edit.setRows(state.spec, key, rows));

  void setSeed(Int64 seed) => _edit(edit.setSeed(state.spec, seed));

  void newSeed() => setSeed(ref.read(mockSeedSourceProvider)());

  void updateRule(int index, pb.MockColumnRule rule) {
    final key = state.selectedKey;
    if (key != null) _edit(edit.replaceRule(state.spec, key, index, rule));
  }

  void changeRuleKind(int index, rules.MockRuleKind kind) {
    final target = state.selectedTarget;
    if (target == null || index >= target.rules.length) return;
    final parent = state.spec.targets
        .where(
          (t) =>
              !isCollectionTarget(t.target) &&
              targetKey(t.target) != state.selectedKey,
        )
        .map((t) => t.target.table)
        .firstOrNull;
    updateRule(
      index,
      rules.changeRuleKind(
        target.rules[index],
        kind,
        fakerKinds: state.fakerKinds,
        now: DateTime.now(),
        parentTable: parent,
      ),
    );
  }

  void moveTarget(String key, int delta) =>
      _edit(edit.moveTarget(state.spec, key, delta), keepOrder: true);

  void removeTarget(String key) {
    final spec = edit.removeTarget(state.spec, key);
    final selected = state.selectedKey == key
        ? spec.targets.firstOrNull?.target
        : null;
    _edit(spec, selectedKey: selected == null ? null : targetKey(selected));
  }

  void setEdgeToNull(pb.MockCycleEdge edge) =>
      _edit(edit.breakEdgeWithNull(state.spec, edge));

  void leaveOutOfCycle(schema_pb.TableRef table) =>
      removeTarget(tableRefKey(table));

  void _edit(pb.MockSpec spec, {bool keepOrder = false, String? selectedKey}) {
    if (state.running) return;
    final next = keepOrder ? spec : edit.orderByForeignKeys(spec);
    state = state.copyWith(
      spec: next,
      selectedKey: selectedKey,
      clearRun: true,
    );
    _previewSoon();
  }

  void _previewSoon({bool immediately = false}) {
    _previewTimer?.cancel();
    if (immediately) {
      unawaited(_preview());
      return;
    }
    _previewTimer = Timer(
      ref.read(mockPreviewDebounceProvider),
      () => unawaited(_preview()),
    );
  }

  Future<void> refreshPreview() => _preview();

  Future<void> _preview() async {
    final generation = ++_previewGeneration;
    final spec = state.spec;
    if (spec.targets.isEmpty || state.openCycles.isNotEmpty) {
      state = state.copyWith(
        previews: const {},
        previewing: false,
        clearPreviewFailure: true,
      );
      return;
    }
    state = state.copyWith(previewing: true);
    try {
      final tables = await _repository.preview(
        sessionId: _sessionId,
        spec: spec,
        rows: previewRowCount,
      );
      if (!ref.mounted || generation != _previewGeneration) return;
      state = state.copyWith(
        previews: {for (final t in tables) targetKey(t.target): t},
        previewing: false,
        clearPreviewFailure: true,
      );
    } on MockFailure catch (failure) {
      if (!ref.mounted || generation != _previewGeneration) return;
      state = state.copyWith(previewing: false, previewFailure: failure);
    } on Object catch (error) {
      if (!ref.mounted || generation != _previewGeneration) return;
      state = state.copyWith(
        previewing: false,
        previewFailure: MockFailure(
          MockErrorKind.MOCK_ERROR_KIND_SERVER,
          '$error',
        ),
      );
    }
  }

  Future<void> run({required MockRunConfirm confirm}) async {
    if (!state.canRun) return;
    final total = edit.totalRows(state.spec);
    var confirmed = false;
    if (_production) {
      if (!await confirm(total) || !ref.mounted) return;
      confirmed = true;
    }
    final failure = await _runOnce(confirmed);
    if (failure != null && failure.needsConfirmation && !confirmed) {
      if (await confirm(total) && ref.mounted) {
        await _runOnce(true);
      } else if (ref.mounted) {
        state = state.copyWith(clearRun: true);
      }
    }
  }

  Future<MockFailure?> _runOnce(bool confirmed) async {
    _previewTimer?.cancel();
    final spec = state.spec;
    state = state.copyWith(
      run: MockRunState(
        targets: [
          for (final t in spec.targets)
            MockTargetRun(
              key: targetKey(t.target),
              label: targetLabel(t.target),
              planned: t.rows.toInt(),
            ),
        ],
      ),
    );
    _cancelTimer = Timer(kCancelDelay, () {
      final run = state.run;
      if (ref.mounted && run != null && run.running) {
        state = state.copyWith(run: run.copyWith(canCancel: true));
      }
    });
    final ended = _runEnded = Completer<void>();
    MockFailure? failure;
    _runSubscription = _repository
        .run(sessionId: _sessionId, spec: spec, confirmed: confirmed)
        .listen(
          (event) {
            if (event is MockErrorEvent) failure = event.failure;
            _onRunEvent(event);
          },
          onError: (Object error) {
            failure = error is MockFailure
                ? error
                : MockFailure(MockErrorKind.MOCK_ERROR_KIND_SERVER, '$error');
            _endRun(failure: failure);
          },
          onDone: () => _endRun(failure: failure),
          cancelOnError: true,
        );
    await ended.future;
    return failure;
  }

  void _onRunEvent(MockRunEvent event) {
    final run = state.run;
    if (!ref.mounted || run == null) return;
    List<MockTargetRun> update(
      pb.MockTargetRef target,
      MockTargetRun Function(MockTargetRun) change,
    ) => [
      for (final t in run.targets) t.key == targetKey(target) ? change(t) : t,
    ];
    state = state.copyWith(
      run: switch (event) {
        MockProgressEvent() => run.copyWith(
          targets: update(
            event.target,
            (t) => t.done ? t : t.progressed(event.rows, event.rowsPerSecond),
          ),
        ),
        MockTargetDoneEvent() => run.copyWith(
          targets: update(
            event.target,
            (t) => t.finished(event.rows, event.elapsedMs),
          ),
        ),
        MockSummaryEvent() => run.copyWith(summary: event),
        MockErrorEvent() => run.copyWith(failure: event.failure),
      },
    );
  }

  void _endRun({MockFailure? failure}) {
    _cancelTimer?.cancel();
    final run = state.run;
    if (ref.mounted && run != null) {
      state = state.copyWith(
        run: run.copyWith(
          running: false,
          canCancel: false,
          failure: run.failure ?? failure,
        ),
      );
    }
    final ended = _runEnded;
    if (ended != null && !ended.isCompleted) ended.complete();
  }

  Future<void> cancelRun() async {
    final run = state.run;
    if (run == null || !run.running || !run.canCancel) return;
    state = state.copyWith(run: run.copyWith(canceled: true, canCancel: false));
    final subscription = _runSubscription;
    _runSubscription = null;
    unawaited(subscription?.cancel());
    _endRun();
  }

  void dismissRun() {
    if (!state.running) state = state.copyWith(clearRun: true);
  }
}

TableRef _tableRefOf(pb.MockTargetRef ref) => ref.hasCollection()
    ? TableRef(
        database: ref.collection.database,
        table: ref.collection.collection,
      )
    : TableRef(
        database: ref.table.database,
        schema: ref.table.schema,
        table: ref.table.table,
      );
