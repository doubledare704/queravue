import 'dart:async';

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/compare_repository.dart';
import '../domain/compare_models.dart';
import '../domain/selection_closure.dart' as closure;

enum DiffPhase { idle, running, ready, failed }

class CompareState {
  const CompareState({
    this.source,
    this.target,
    this.phase = DiffPhase.idle,
    this.step = '',
    this.summary,
    this.changes = const [],
    this.selected = const {},
    this.acknowledged = const {},
    this.riskFilter = const {},
    this.query = '',
    this.notice = '',
    this.preview,
    this.previewing = false,
    this.applying = false,
    this.outcome,
    this.zeroDifferenceProof = false,
    this.error,
  });

  final CompareSideRef? source;
  final CompareSideRef? target;
  final DiffPhase phase;
  final String step;
  final SchemaDiffSummary? summary;
  final List<SchemaChangeRow> changes;
  final Set<String> selected;
  final Set<String> acknowledged;
  final Set<ChangeRisk> riskFilter;
  final String query;
  final String notice;
  final MigrationPreview? preview;
  final bool previewing;
  final bool applying;
  final MigrationOutcome? outcome;
  final bool zeroDifferenceProof;
  final String? error;

  bool get canRun =>
      source != null &&
      target != null &&
      source!.connectionId.isNotEmpty &&
      target!.connectionId.isNotEmpty &&
      phase != DiffPhase.running &&
      !applying;

  Map<String, SchemaChangeRow> get byId => {for (final c in changes) c.id: c};

  List<SchemaChangeRow> get visible {
    final q = query.trim().toLowerCase();
    return [
      for (final c in changes)
        if ((riskFilter.isEmpty || riskFilter.contains(c.risk)) &&
            (q.isEmpty ||
                c.table.toLowerCase().contains(q) ||
                c.summary.toLowerCase().contains(q)))
          c,
    ];
  }

  List<String> get unacknowledgedBreaks =>
      closure.unacknowledgedBreaks(byId, selected, acknowledged);

  bool get canPreview =>
      selected.isNotEmpty &&
      phase == DiffPhase.ready &&
      !previewing &&
      !applying;

  bool get canApply =>
      preview != null &&
      preview!.statements.isNotEmpty &&
      !previewing &&
      !applying &&
      unacknowledgedBreaks.isEmpty;

  CompareState copyWith({
    CompareSideRef? source,
    CompareSideRef? target,
    DiffPhase? phase,
    String? step,
    SchemaDiffSummary? summary,
    List<SchemaChangeRow>? changes,
    Set<String>? selected,
    Set<String>? acknowledged,
    Set<ChangeRisk>? riskFilter,
    String? query,
    String? notice,
    MigrationPreview? preview,
    bool clearPreview = false,
    bool? previewing,
    bool? applying,
    MigrationOutcome? outcome,
    bool clearOutcome = false,
    bool? zeroDifferenceProof,
    String? error,
    bool clearError = false,
  }) => CompareState(
    source: source ?? this.source,
    target: target ?? this.target,
    phase: phase ?? this.phase,
    step: step ?? this.step,
    summary: summary ?? this.summary,
    changes: changes ?? this.changes,
    selected: selected ?? this.selected,
    acknowledged: acknowledged ?? this.acknowledged,
    riskFilter: riskFilter ?? this.riskFilter,
    query: query ?? this.query,
    notice: notice ?? this.notice,
    preview: clearPreview ? null : preview ?? this.preview,
    previewing: previewing ?? this.previewing,
    applying: applying ?? this.applying,
    outcome: clearOutcome ? null : outcome ?? this.outcome,
    zeroDifferenceProof: zeroDifferenceProof ?? this.zeroDifferenceProof,
    error: clearError ? null : error ?? this.error,
  );
}

final compareControllerProvider =
    NotifierProvider.family<CompareController, CompareState, String>(
      CompareController.new,
    );

class CompareController extends Notifier<CompareState> {
  CompareController(this.tabId);

  final String tabId;
  StreamSubscription<SchemaDiffEvent>? _running;
  var _generation = 0;
  String? _openDiffId;
  Completer<void>? _runDone;

  @override
  CompareState build() {
    final repo = ref.read(compareRepositoryProvider);
    ref.onDispose(() {
      _generation++;
      unawaited(_running?.cancel());
      final id = _openDiffId;
      if (id != null) unawaited(_closeQuietly(repo, id));
    });
    return const CompareState();
  }

  CompareRepository get _repo => ref.read(compareRepositoryProvider);

  void setSource(CompareSideRef side) => _setSide(source: side);

  void setTarget(CompareSideRef side) => _setSide(target: side);

  void _setSide({CompareSideRef? source, CompareSideRef? target}) {
    if (state.applying) return;
    _discardResults();
    state = CompareState(
      source: source ?? state.source,
      target: target ?? state.target,
    );
  }

  Future<void> swapSides() async {
    if (state.applying) return;
    _discardResults();
    final ran = state.phase != DiffPhase.idle;
    state = CompareState(source: state.target, target: state.source);
    if (ran && state.canRun) await run();
  }

  Future<void> run({bool afterApply = false}) async {
    if (!state.canRun) return;
    _discardResults();
    final generation = ++_generation;
    final outcome = afterApply ? state.outcome : null;
    state = CompareState(
      source: state.source,
      target: state.target,
      phase: DiffPhase.running,
      outcome: outcome,
    );
    final done = _runDone = Completer<void>();
    SchemaDiffSummary? summary;
    _running = _repo
        .startSchemaDiff(state.source!, state.target!)
        .listen(
          (event) {
            if (generation != _generation) return;
            switch (event) {
              case SchemaDiffProgress(:final step):
                state = state.copyWith(step: step);
              case SchemaDiffFinished(summary: final s):
                summary = s;
            }
          },
          onError: (Object e) {
            if (generation == _generation) _fail(e);
            if (!done.isCompleted) done.complete();
          },
          onDone: () {
            if (!done.isCompleted) done.complete();
          },
          cancelOnError: true,
        );
    await done.future;
    if (generation != _generation) return;
    if (summary == null) {
      if (state.phase == DiffPhase.running) {
        _fail('the comparison ended without a result');
      }
      return;
    }
    try {
      _openDiffId = summary!.diffId;
      final changes = await _repo.loadChanges(summary!.diffId);
      if (generation != _generation) return;
      state = state.copyWith(
        phase: DiffPhase.ready,
        summary: summary,
        changes: changes,
        zeroDifferenceProof:
            afterApply && changes.isEmpty && summary!.notMigrated.isEmpty,
      );
    } on Object catch (e) {
      if (generation == _generation) _fail(e);
    }
  }

  void cancelRun() {
    if (state.phase != DiffPhase.running) return;
    _discardResults();
    state = CompareState(source: state.source, target: state.target);
  }

  void _discardResults() {
    _generation++;
    unawaited(_running?.cancel());
    _running = null;
    if (!(_runDone?.isCompleted ?? true)) _runDone!.complete();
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

  void _fail(Object e) => state = state.copyWith(
    phase: DiffPhase.failed,
    error: e is CompareFailure ? e.toString() : 'Comparison failed: $e',
  );

  void setQuery(String query) => state = state.copyWith(query: query);

  void toggleRisk(ChangeRisk risk) {
    final next = {...state.riskFilter};
    if (!next.remove(risk)) next.add(risk);
    state = state.copyWith(riskFilter: next);
  }

  void toggle(String id) {
    if (state.selected.contains(id)) {
      _apply(closure.deselect(state.byId, state.selected, [id]), added: false);
    } else {
      _apply(closure.select(state.byId, state.selected, [id]), added: true);
    }
  }

  void selectAllVisible() => _apply(
    closure.select(state.byId, state.selected, [
      for (final c in state.visible) c.id,
    ]),
    added: true,
  );

  void clearSelection() => state = state.copyWith(
    selected: const {},
    acknowledged: const {},
    notice: '',
    clearPreview: true,
  );

  void _apply(closure.SelectionChange change, {required bool added}) {
    final byId = state.byId;
    final names = change.pulledIn
        .map((id) => byId[id]?.summary ?? id)
        .take(3)
        .join(', ');
    final n = change.pulledIn.length;
    final notice = n == 0
        ? ''
        : added
        ? 'Also selected $n required change${n == 1 ? '' : 's'}: $names'
        : 'Also deselected $n change${n == 1 ? '' : 's'} that depend on it: $names';
    state = state.copyWith(
      selected: change.selected,
      acknowledged: {
        for (final id in state.acknowledged)
          if (change.selected.contains(id)) id,
      },
      notice: notice,
      clearPreview: true,
      clearOutcome: true,
    );
  }

  void acknowledge(String id, {required bool value}) {
    final next = {...state.acknowledged};
    value ? next.add(id) : next.remove(id);
    state = state.copyWith(acknowledged: next);
  }

  Future<void> buildPreview() async {
    if (!state.canPreview) return;
    state = state.copyWith(previewing: true, clearError: true);
    final generation = _generation;
    final requested = state.selected;
    try {
      final preview = await _repo.buildMigration(
        state.summary!.diffId,
        requested,
      );
      if (generation != _generation || !setEquals(requested, state.selected)) {
        if (generation == _generation) {
          state = state.copyWith(previewing: false);
        }
        return;
      }
      final added = preview.addedChangeIds.toSet();
      state = state.copyWith(
        preview: preview,
        previewing: false,
        selected: {...state.selected, ...added},
        notice: added.isEmpty
            ? state.notice
            : 'Also selected ${added.length} required change'
                  '${added.length == 1 ? '' : 's'} for the migration',
      );
    } on Object catch (e) {
      if (generation != _generation) return;
      state = state.copyWith(
        previewing: false,
        error: e is CompareFailure ? e.toString() : 'Preview failed: $e',
      );
    }
  }

  /// [confirmed] must come from the confirmation dialog.
  Future<void> apply({required bool confirmed}) async {
    if (!state.canApply) return;
    state = state.copyWith(
      applying: true,
      clearError: true,
      clearOutcome: true,
    );
    try {
      final outcome = await _repo.applyMigration(
        state.summary!.diffId,
        state.selected,
        confirmed: confirmed,
        acknowledged: state.acknowledged,
      );
      state = state.copyWith(applying: false, outcome: outcome);
    } on Object catch (e) {
      state = state.copyWith(
        applying: false,
        error: e is CompareFailure ? e.toString() : 'Apply failed: $e',
      );
      return;
    }
    await run(afterApply: true);
  }
}
