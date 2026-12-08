import 'dart:async';
import 'dart:collection';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/compare_repository.dart';
import '../domain/compare_models.dart';
import '../domain/data_compare_models.dart';
import 'compare_controller.dart';

class DataCompareState {
  const DataCompareState({
    this.source,
    this.target,
    this.proposing = false,
    this.pairs = const [],
    this.refused = const [],
    this.phase = DiffPhase.idle,
    this.diffId,
    this.readAt,
    this.pairProgress = const {},
    this.pairCounts = const {},
    this.activePairIndex = 0,
    this.kindFilter = DiffRowKind.any,
    this.keyFilter = '',
    this.rows = const [],
    this.nextPageToken = '',
    this.loadingRows = false,
    this.focusedIndex = -1,
    this.rowPairs = const {},
    this.loadingRowPair = false,
    this.selectionMode = SyncSelectionMode.all,
    this.selectedKinds = const {DiffRowKind.onlySource, DiffRowKind.changed},
    this.checkedKeys = const {},
    this.direction = SyncDirection.sourceToTarget,
    this.includeDeletes = false,
    this.previewingScript = false,
    this.scriptPreview,
    this.applying = false,
    this.applyCommitted = 0,
    this.applyTotal = 0,
    this.applyOutcome,
    this.dryRunOutcome,
    this.zeroDifferenceProof = false,
    this.rowsStale = false,
    this.error,
  });

  final CompareSideRef? source;
  final CompareSideRef? target;
  final bool proposing;
  final List<TablePairConfig> pairs;
  final List<CompareFailure> refused;
  final DiffPhase phase;
  final String? diffId;
  final DateTime? readAt;
  final Map<int, (int, int)> pairProgress;
  final Map<int, PairCountsModel> pairCounts;
  final int activePairIndex;
  final DiffRowKind kindFilter;
  final String keyFilter;
  final List<DiffRowRefModel> rows;
  final String nextPageToken;
  final bool loadingRows;
  final int focusedIndex;
  final Map<String, RowPairData> rowPairs;
  final bool loadingRowPair;
  final SyncSelectionMode selectionMode;
  final Set<DiffRowKind> selectedKinds;
  final Set<DiffRowKey> checkedKeys;
  final SyncDirection direction;
  final bool includeDeletes;
  final bool previewingScript;
  final SyncScriptPreview? scriptPreview;
  final bool applying;
  final int applyCommitted;
  final int applyTotal;
  final ApplySyncOutcome? applyOutcome;
  final ApplySyncOutcome? dryRunOutcome;
  final bool zeroDifferenceProof;
  final bool rowsStale;
  final String? error;

  bool get hasSides =>
      source != null &&
      target != null &&
      source!.connectionId.isNotEmpty &&
      target!.connectionId.isNotEmpty;

  bool get canPropose =>
      hasSides && !proposing && phase != DiffPhase.running && !applying;

  bool get canStart =>
      hasSides &&
      pairs.isNotEmpty &&
      phase != DiffPhase.running &&
      !proposing &&
      !applying;

  bool get isReady => phase == DiffPhase.ready && diffId != null;

  bool get hasSelection => switch (selectionMode) {
    SyncSelectionMode.all => true,
    SyncSelectionMode.byKind => selectedKinds.isNotEmpty,
    SyncSelectionMode.checkedRows => checkedKeys.isNotEmpty,
  };

  bool get canPreviewScript =>
      isReady && !previewingScript && !applying && hasSelection;

  bool get canApply => isReady && !applying && hasSelection;

  PairCountsModel? get activeCounts => pairCounts[activePairIndex];

  DiffRowRefModel? get focusedRow =>
      focusedIndex >= 0 && focusedIndex < rows.length
      ? rows[focusedIndex]
      : null;

  RowPairData? get focusedRowPair {
    final row = focusedRow;
    return row == null ? null : rowPairs[row.key.canonical];
  }

  List<SyncSelectionSpec> buildSelections() {
    if (pairs.isEmpty) return const [];
    return switch (selectionMode) {
      SyncSelectionMode.all => [
        for (var i = 0; i < pairs.length; i++)
          SyncSelectionSpec(
            pair: i,
            kinds: {
              DiffRowKind.onlySource,
              DiffRowKind.changed,
              if (includeDeletes) DiffRowKind.onlyTarget,
            },
          ),
      ],
      SyncSelectionMode.byKind => [
        SyncSelectionSpec(pair: activePairIndex, kinds: selectedKinds),
      ],
      SyncSelectionMode.checkedRows => [
        SyncSelectionSpec(
          pair: activePairIndex,
          keys: checkedKeys.toList(),
        ),
      ],
    };
  }

  DataCompareState copyWith({
    CompareSideRef? source,
    CompareSideRef? target,
    bool? proposing,
    List<TablePairConfig>? pairs,
    List<CompareFailure>? refused,
    DiffPhase? phase,
    String? diffId,
    bool clearDiffId = false,
    DateTime? readAt,
    bool clearReadAt = false,
    Map<int, (int, int)>? pairProgress,
    Map<int, PairCountsModel>? pairCounts,
    int? activePairIndex,
    DiffRowKind? kindFilter,
    String? keyFilter,
    List<DiffRowRefModel>? rows,
    String? nextPageToken,
    bool? loadingRows,
    int? focusedIndex,
    Map<String, RowPairData>? rowPairs,
    bool? loadingRowPair,
    SyncSelectionMode? selectionMode,
    Set<DiffRowKind>? selectedKinds,
    Set<DiffRowKey>? checkedKeys,
    SyncDirection? direction,
    bool? includeDeletes,
    bool? previewingScript,
    SyncScriptPreview? scriptPreview,
    bool clearScriptPreview = false,
    bool? applying,
    int? applyCommitted,
    int? applyTotal,
    ApplySyncOutcome? applyOutcome,
    bool clearApplyOutcome = false,
    ApplySyncOutcome? dryRunOutcome,
    bool clearDryRunOutcome = false,
    bool? zeroDifferenceProof,
    bool? rowsStale,
    String? error,
    bool clearError = false,
  }) => DataCompareState(
    source: source ?? this.source,
    target: target ?? this.target,
    proposing: proposing ?? this.proposing,
    pairs: pairs ?? this.pairs,
    refused: refused ?? this.refused,
    phase: phase ?? this.phase,
    diffId: clearDiffId ? null : diffId ?? this.diffId,
    readAt: clearReadAt ? null : readAt ?? this.readAt,
    pairProgress: pairProgress ?? this.pairProgress,
    pairCounts: pairCounts ?? this.pairCounts,
    activePairIndex: activePairIndex ?? this.activePairIndex,
    kindFilter: kindFilter ?? this.kindFilter,
    keyFilter: keyFilter ?? this.keyFilter,
    rows: rows ?? this.rows,
    nextPageToken: nextPageToken ?? this.nextPageToken,
    loadingRows: loadingRows ?? this.loadingRows,
    focusedIndex: focusedIndex ?? this.focusedIndex,
    rowPairs: rowPairs ?? this.rowPairs,
    loadingRowPair: loadingRowPair ?? this.loadingRowPair,
    selectionMode: selectionMode ?? this.selectionMode,
    selectedKinds: selectedKinds ?? this.selectedKinds,
    checkedKeys: checkedKeys ?? this.checkedKeys,
    direction: direction ?? this.direction,
    includeDeletes: includeDeletes ?? this.includeDeletes,
    previewingScript: previewingScript ?? this.previewingScript,
    scriptPreview: clearScriptPreview
        ? null
        : scriptPreview ?? this.scriptPreview,
    applying: applying ?? this.applying,
    applyCommitted: applyCommitted ?? this.applyCommitted,
    applyTotal: applyTotal ?? this.applyTotal,
    applyOutcome: clearApplyOutcome ? null : applyOutcome ?? this.applyOutcome,
    dryRunOutcome: clearDryRunOutcome
        ? null
        : dryRunOutcome ?? this.dryRunOutcome,
    zeroDifferenceProof: zeroDifferenceProof ?? this.zeroDifferenceProof,
    rowsStale: rowsStale ?? this.rowsStale,
    error: clearError ? null : error ?? this.error,
  );
}

final dataCompareControllerProvider =
    NotifierProvider.family<DataCompareController, DataCompareState, String>(
      DataCompareController.new,
    );

class DataCompareController extends Notifier<DataCompareState> {
  DataCompareController(this.tabId);

  static const _maxRowPairCache = 100;
  static const _maxLoadedRows = 10000;
  static const _pageSize = 100;

  final String tabId;
  StreamSubscription<DataDiffEvent>? _diffSub;
  StreamSubscription<ApplySyncEvent>? _applySub;
  Completer<void>? _diffDone;
  Completer<void>? _applyDone;
  final LinkedHashMap<String, RowPairData> _rowCache = LinkedHashMap();
  String? _openDiffId;
  bool _activeApplyDryRun = false;
  var _generation = 0;
  var _pageGeneration = 0;
  var _pairGeneration = 0;

  CompareRepository get _repo => ref.read(compareRepositoryProvider);

  @override
  DataCompareState build() {
    final repo = ref.read(compareRepositoryProvider);
    final initial = ref.read(compareControllerProvider(tabId));
    ref.listen(
      compareControllerProvider(tabId).select((s) => (s.source, s.target)),
      (_, next) => _onSidesChanged(next.$1, next.$2),
    );
    ref.onDispose(() {
      _generation++;
      unawaited(_diffSub?.cancel());
      unawaited(_applySub?.cancel());
      _rowCache.clear();
      final id = _openDiffId;
      _openDiffId = null;
      if (id != null) unawaited(_closeQuietly(repo, id));
    });
    return DataCompareState(source: initial.source, target: initial.target);
  }

  void _onSidesChanged(CompareSideRef? source, CompareSideRef? target) {
    if (state.applying) return;
    _discardRun();
    state = DataCompareState(source: source, target: target);
  }

  Future<void> proposePairs() async {
    if (!state.canPropose) return;
    _discardRun();
    final generation = ++_generation;
    state = state.copyWith(
      proposing: true,
      clearError: true,
      refused: const [],
    );
    try {
      final result = await _repo.proposePairs(state.source!, state.target!);
      if (generation != _generation) return;
      state = state.copyWith(
        proposing: false,
        pairs: result.pairs,
        refused: result.refused,
        activePairIndex: 0,
        phase: DiffPhase.idle,
      );
    } on Object catch (e) {
      if (generation != _generation) return;
      state = state.copyWith(proposing: false, error: _errorText(e));
    }
  }

  void updatePair(int index, TablePairConfig pair) {
    if (state.applying || state.phase == DiffPhase.running) return;
    if (index < 0 || index >= state.pairs.length) return;
    final next = [...state.pairs];
    next[index] = pair;
    _resetRunForPairEdit(pairs: next);
  }

  void addPair(TablePairConfig pair) {
    if (state.applying || state.phase == DiffPhase.running) return;
    _resetRunForPairEdit(pairs: [...state.pairs, pair]);
  }

  void removePair(int index) {
    if (state.applying || state.phase == DiffPhase.running) return;
    if (index < 0 || index >= state.pairs.length) return;
    final next = [...state.pairs]..removeAt(index);
    final active = state.activePairIndex.clamp(
      0,
      next.isEmpty ? 0 : next.length - 1,
    );
    _resetRunForPairEdit(pairs: next, activePairIndex: active);
  }

  void _resetRunForPairEdit({
    required List<TablePairConfig> pairs,
    int? activePairIndex,
  }) {
    if (state.diffId != null || state.phase != DiffPhase.idle) {
      _discardRun();
      state = state.copyWith(
        pairs: pairs,
        activePairIndex: activePairIndex ?? state.activePairIndex,
        phase: DiffPhase.idle,
        clearDiffId: true,
        clearReadAt: true,
        pairProgress: const {},
        pairCounts: const {},
        rows: const [],
        nextPageToken: '',
        focusedIndex: -1,
        rowPairs: const {},
        checkedKeys: const {},
        clearScriptPreview: true,
        clearApplyOutcome: true,
        clearDryRunOutcome: true,
        zeroDifferenceProof: false,
        rowsStale: false,
        clearError: true,
      );
      return;
    }
    state = state.copyWith(
      pairs: pairs,
      activePairIndex: activePairIndex ?? state.activePairIndex,
      clearError: true,
    );
  }

  Future<void> startDataDiff({bool afterApply = false}) async {
    if (!state.canStart) return;
    _discardRun();
    final generation = ++_generation;
    state = state.copyWith(
      phase: DiffPhase.running,
      clearDiffId: true,
      clearReadAt: true,
      pairProgress: const {},
      pairCounts: const {},
      rows: const [],
      nextPageToken: '',
      focusedIndex: -1,
      rowPairs: const {},
      checkedKeys: const {},
      clearScriptPreview: true,
      clearDryRunOutcome: true,
      applyOutcome: afterApply ? state.applyOutcome : null,
      clearApplyOutcome: !afterApply,
      zeroDifferenceProof: false,
      rowsStale: false,
      clearError: true,
    );

    final done = _diffDone = Completer<void>();
    String? finishedDiffId;
    DateTime? finishedReadAt;

    _diffSub = _repo
        .startDataDiff(state.source!, state.target!, state.pairs)
        .listen(
          (event) {
            if (generation != _generation) return;
            switch (event) {
              case DataDiffProgressEvent(
                :final pair,
                :final sourceRows,
                :final targetRows,
              ):
                state = state.copyWith(
                  pairProgress: {
                    ...state.pairProgress,
                    pair: (sourceRows, targetRows),
                  },
                );
              case DataDiffPairDoneEvent(:final counts):
                state = state.copyWith(
                  pairCounts: {...state.pairCounts, counts.pair: counts},
                );
              case DataDiffDoneEvent(:final diffId, :final readAt):
                finishedDiffId = diffId;
                finishedReadAt = readAt;
            }
          },
          onError: (Object e) {
            if (generation == _generation) {
              state = state.copyWith(
                phase: DiffPhase.failed,
                error: _errorText(e),
              );
            }
            if (!done.isCompleted) done.complete();
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          cancelOnError: true,
        );

    await done.future;
    if (generation != _generation) return;
    if (finishedDiffId == null) {
      if (state.phase == DiffPhase.running) {
        state = state.copyWith(
          phase: DiffPhase.failed,
          error: 'Data comparison ended without a result',
        );
      }
      return;
    }

    final allZero =
        state.pairCounts.values.isNotEmpty &&
        state.pairCounts.values.every((c) => c.totalDiff == 0);
    _openDiffId = finishedDiffId;
    state = state.copyWith(
      phase: DiffPhase.ready,
      diffId: finishedDiffId,
      readAt: finishedReadAt,
      zeroDifferenceProof: afterApply && allZero,
    );
    await _loadPage(reset: true);
  }

  void cancelDataDiff() {
    if (state.phase != DiffPhase.running) return;
    _discardRun();
    state = state.copyWith(
      phase: DiffPhase.idle,
      pairProgress: const {},
      clearError: true,
    );
  }

  Future<void> selectPair(int index) async {
    if (index < 0 || index >= state.pairs.length) return;
    if (index == state.activePairIndex) return;
    _pageGeneration++;
    _pairGeneration++;
    _rowCache.clear();
    state = state.copyWith(
      activePairIndex: index,
      rows: const [],
      nextPageToken: '',
      focusedIndex: -1,
      rowPairs: const {},
      checkedKeys: const {},
      clearScriptPreview: true,
    );
    if (state.isReady) await _loadPage(reset: true);
  }

  Future<void> setKindFilter(DiffRowKind kind) async {
    if (kind == state.kindFilter) return;
    _pageGeneration++;
    state = state.copyWith(kindFilter: kind);
    if (state.isReady) await _loadPage(reset: true);
  }

  Future<void> setKeyFilter(String keyFilter) async {
    if (keyFilter == state.keyFilter) return;
    _pageGeneration++;
    state = state.copyWith(keyFilter: keyFilter);
    if (state.isReady) await _loadPage(reset: true);
  }

  Future<void> loadNextPage() async {
    if (!state.isReady || state.loadingRows || state.nextPageToken.isEmpty) {
      return;
    }
    if (state.rows.length >= _maxLoadedRows) return;
    await _loadPage(reset: false);
  }

  Future<void> _loadPage({required bool reset}) async {
    final diffId = state.diffId;
    if (diffId == null) return;
    final generation = _generation;
    final pageGen = reset ? ++_pageGeneration : _pageGeneration;
    state = state.copyWith(loadingRows: true);
    final keyText = state.keyFilter.trim();
    final keyFilter = keyText.isEmpty
        ? null
        : DiffRowKey([for (final p in keyText.split(',')) p.trim()]);
    try {
      final page = await _repo.listDiffRows(
        diffId,
        pair: state.activePairIndex,
        kind: state.kindFilter,
        keyFilter: keyFilter,
        pageToken: reset ? '' : state.nextPageToken,
        pageSize: _pageSize,
      );
      if (generation != _generation || pageGen != _pageGeneration) return;
      final combined = reset ? page.rows : [...state.rows, ...page.rows];
      final capped = combined.length > _maxLoadedRows
          ? combined.sublist(0, _maxLoadedRows)
          : combined;
      final nextToken = combined.length >= _maxLoadedRows
          ? ''
          : page.nextPageToken;
      state = state.copyWith(
        rows: capped,
        nextPageToken: nextToken,
        loadingRows: false,
        focusedIndex: reset
            ? (capped.isEmpty ? -1 : 0)
            : state.focusedIndex,
      );
      if (reset && capped.isNotEmpty) {
        await _ensureRowPair(capped.first.key);
      }
    } on Object catch (e) {
      if (generation != _generation || pageGen != _pageGeneration) return;
      state = state.copyWith(loadingRows: false, error: _errorText(e));
    }
  }

  Future<void> focusRow(int index) async {
    if (index < 0 || index >= state.rows.length) return;
    state = state.copyWith(focusedIndex: index);
    if (index >= state.rows.length - 10 && state.nextPageToken.isNotEmpty) {
      unawaited(loadNextPage());
    }
    await _ensureRowPair(state.rows[index].key);
  }

  Future<void> moveFocus(int delta) async {
    if (state.rows.isEmpty) return;
    final current = state.focusedIndex < 0 ? 0 : state.focusedIndex;
    final next = (current + delta).clamp(0, state.rows.length - 1);
    await focusRow(next);
  }

  Future<void> _ensureRowPair(DiffRowKey key) async {
    final canonical = key.canonical;
    if (_rowCache.containsKey(canonical)) {
      final cached = _rowCache.remove(canonical)!;
      _rowCache[canonical] = cached;
      return;
    }
    final diffId = state.diffId;
    if (diffId == null) return;
    final generation = _generation;
    final pairGen = _pairGeneration;
    state = state.copyWith(loadingRowPair: true);
    try {
      final fetched = await _repo.getRowPairs(
        diffId,
        pair: state.activePairIndex,
        keys: [key],
      );
      if (generation != _generation || pairGen != _pairGeneration) return;
      for (final p in fetched) {
        _rowCache[p.key.canonical] = p;
        while (_rowCache.length > _maxRowPairCache) {
          _rowCache.remove(_rowCache.keys.first);
        }
      }
      state = state.copyWith(
        loadingRowPair: false,
        rowPairs: Map.unmodifiable(_rowCache),
      );
    } on Object catch (e) {
      if (generation != _generation || pairGen != _pairGeneration) return;
      state = state.copyWith(loadingRowPair: false, error: _errorText(e));
    }
  }

  void setSelectionMode(SyncSelectionMode mode) {
    state = state.copyWith(selectionMode: mode, clearScriptPreview: true);
  }

  void toggleKindSelection(DiffRowKind kind) {
    final next = {...state.selectedKinds};
    if (!next.remove(kind)) next.add(kind);
    state = state.copyWith(selectedKinds: next, clearScriptPreview: true);
  }

  void toggleRowSelection(DiffRowKey key) {
    final next = {...state.checkedKeys};
    if (!next.remove(key)) next.add(key);
    state = state.copyWith(
      selectionMode: SyncSelectionMode.checkedRows,
      checkedKeys: next,
      clearScriptPreview: true,
    );
  }

  void toggleFocusedRowSelection() {
    final row = state.focusedRow;
    if (row != null) toggleRowSelection(row.key);
  }

  void selectAllLoaded() {
    state = state.copyWith(
      selectionMode: SyncSelectionMode.checkedRows,
      checkedKeys: {for (final r in state.rows) r.key},
      clearScriptPreview: true,
    );
  }

  void clearSelection() {
    state = state.copyWith(
      checkedKeys: const {},
      clearScriptPreview: true,
    );
  }

  void setDirection(SyncDirection direction) {
    state = state.copyWith(
      direction: direction,
      clearScriptPreview: true,
      clearError: true,
    );
  }

  void setIncludeDeletes(bool value) {
    state = state.copyWith(
      includeDeletes: value,
      clearScriptPreview: true,
    );
  }

  Future<void> buildSyncScript() async {
    if (!state.canPreviewScript) return;
    final generation = _generation;
    state = state.copyWith(previewingScript: true, clearError: true);
    try {
      final preview = await _repo.buildSyncScript(
        state.diffId!,
        selections: state.buildSelections(),
        direction: state.direction,
        includeDeletes: state.includeDeletes,
      );
      if (generation != _generation) return;
      state = state.copyWith(previewingScript: false, scriptPreview: preview);
    } on Object catch (e) {
      if (generation != _generation) return;
      state = state.copyWith(previewingScript: false, error: _errorText(e));
    }
  }

  Future<void> applySync({
    required bool dryRun,
    required bool confirmed,
  }) async {
    if (!state.canApply) return;
    final generation = _generation;
    unawaited(_applySub?.cancel());
    _activeApplyDryRun = dryRun;
    state = state.copyWith(
      applying: true,
      applyCommitted: 0,
      applyTotal: 0,
      clearError: true,
      clearApplyOutcome: !dryRun,
      clearDryRunOutcome: dryRun,
    );
    final done = _applyDone = Completer<void>();
    ApplySyncOutcome? outcome;
    var failed = false;

    _applySub = _repo
        .applySync(
          state.diffId!,
          selections: state.buildSelections(),
          direction: state.direction,
          dryRun: dryRun,
          includeDeletes: state.includeDeletes,
          confirmed: confirmed,
        )
        .listen(
          (event) {
            if (generation != _generation) return;
            switch (event) {
              case ApplySyncProgressEvent(:final committed, :final total):
                state = state.copyWith(
                  applyCommitted: committed,
                  applyTotal: total,
                );
              case ApplySyncDoneEvent(:final result):
                outcome = result;
            }
          },
          onError: (Object e) {
            failed = true;
            if (generation == _generation) {
              if (dryRun) {
                state = state.copyWith(applying: false, error: _errorText(e));
                _syncSidesIfDrifted();
              } else {
                _markApplyInterrupted(detail: _errorText(e));
              }
            }
            if (!done.isCompleted) done.complete();
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          cancelOnError: true,
        );

    await done.future;
    if (generation != _generation || failed) return;
    if (outcome != null) {
      state = state.copyWith(
        applying: false,
        applyOutcome: dryRun ? state.applyOutcome : outcome,
        dryRunOutcome: dryRun ? outcome : state.dryRunOutcome,
        rowsStale: dryRun ? state.rowsStale : true,
      );
      _syncSidesIfDrifted();
    } else if (state.applying) {
      if (dryRun) {
        state = state.copyWith(applying: false);
        _syncSidesIfDrifted();
      } else {
        _markApplyInterrupted();
      }
    }
  }

  void cancelApply() {
    if (!state.applying) return;
    unawaited(_applySub?.cancel());
    _applySub = null;
    if (!(_applyDone?.isCompleted ?? true)) _applyDone!.complete();
    if (_activeApplyDryRun) {
      state = state.copyWith(applying: false);
      _syncSidesIfDrifted();
      return;
    }
    _markApplyInterrupted();
  }

  void _markApplyInterrupted({String? detail}) {
    _discardRun();
    final message = detail == null
        ? 'Apply was interrupted; re-run the comparison to see what changed'
        : '$detail. Apply was interrupted; re-run the comparison to see what changed';
    state = state.copyWith(
      phase: DiffPhase.idle,
      clearDiffId: true,
      clearReadAt: true,
      rows: const [],
      nextPageToken: '',
      focusedIndex: -1,
      rowPairs: const {},
      checkedKeys: const {},
      clearScriptPreview: true,
      applying: false,
      rowsStale: false,
      error: message,
    );
    _syncSidesIfDrifted();
  }

  void _syncSidesIfDrifted() {
    final current = ref.read(compareControllerProvider(tabId));
    if (current.source != state.source || current.target != state.target) {
      _onSidesChanged(current.source, current.target);
    }
  }

  Future<void> reDiffAfterApply() => startDataDiff(afterApply: true);

  void _discardRun() {
    _generation++;
    _pageGeneration++;
    _pairGeneration++;
    unawaited(_diffSub?.cancel());
    _diffSub = null;
    unawaited(_applySub?.cancel());
    _applySub = null;
    if (!(_diffDone?.isCompleted ?? true)) _diffDone!.complete();
    if (!(_applyDone?.isCompleted ?? true)) _applyDone!.complete();
    _rowCache.clear();
    final id = _openDiffId;
    _openDiffId = null;
    if (id != null) unawaited(_closeQuietly(_repo, id));
  }

  Future<void> _closeQuietly(CompareRepository repo, String id) async {
    try {
      await repo.closeDiff(id);
    } on Object {
      return;
    }
  }

  String _errorText(Object e) =>
      e is CompareFailure ? e.toString() : 'Data comparison failed';
}
