import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../compare/data/compare_repository.dart';
import '../../compare/domain/compare_models.dart';
import '../../compare/domain/data_compare_models.dart';
import '../data/sync_repository.dart';
import '../domain/sync_models.dart';
import 'job_editor_controller.dart';

@immutable
class SyncPreflightState {
  const SyncPreflightState({
    this.running = false,
    this.loadingTables = false,
    this.checkedSpec,
    this.result,
    this.acceptedSpec,
    this.refused = const [],
    this.proposedOnce = false,
    this.sourceNamespace = '',
    this.targetNamespace = '',
    this.errorText,
    this.droppingOrphans = const {},
  });

  final bool running;
  final bool loadingTables;
  final SyncDraft? checkedSpec;
  final PreflightModel? result;
  final SyncDraft? acceptedSpec;
  final List<CompareFailure> refused;
  final bool proposedOnce;
  final String sourceNamespace;
  final String targetNamespace;
  final String? errorText;
  final Set<String> droppingOrphans;

  SyncPreflightState copyWith({
    bool? running,
    bool? loadingTables,
    SyncDraft? checkedSpec,
    PreflightModel? result,
    SyncDraft? acceptedSpec,
    List<CompareFailure>? refused,
    bool? proposedOnce,
    String? sourceNamespace,
    String? targetNamespace,
    String? errorText,
    bool clearError = false,
    Set<String>? droppingOrphans,
  }) => SyncPreflightState(
    running: running ?? this.running,
    loadingTables: loadingTables ?? this.loadingTables,
    checkedSpec: checkedSpec ?? this.checkedSpec,
    result: result ?? this.result,
    acceptedSpec: acceptedSpec ?? this.acceptedSpec,
    refused: refused ?? this.refused,
    proposedOnce: proposedOnce ?? this.proposedOnce,
    sourceNamespace: sourceNamespace ?? this.sourceNamespace,
    targetNamespace: targetNamespace ?? this.targetNamespace,
    errorText: clearError ? null : (errorText ?? this.errorText),
    droppingOrphans: droppingOrphans ?? this.droppingOrphans,
  );

  // Accepting unlimited WAL answers the preflight; it does not make it stale.
  PreflightModel? resultFor(SyncDraft spec) =>
      _sameChecks(checkedSpec, spec) ? result : null;

  bool accepted(SyncDraft spec) => _sameChecks(acceptedSpec, spec);

  String? blockerFor(SyncDraft spec) {
    final current = resultFor(spec);
    if (current == null) return 'Run the preflight before saving.';
    if (current.hasFailures && !accepted(spec)) {
      return 'Fix the failed checks or accept them to save.';
    }
    if (current.unboundedWal && !spec.allowUnboundedWal) {
      return 'Accept unlimited WAL or limit it on the source to save.';
    }
    return null;
  }

  static bool _sameChecks(SyncDraft? checked, SyncDraft spec) =>
      checked?.copyWith(allowUnboundedWal: spec.allowUnboundedWal) == spec;
}

final syncPreflightControllerProvider = NotifierProvider.autoDispose
    .family<SyncPreflightController, SyncPreflightState, JobEditorRequest>(
      SyncPreflightController.new,
    );

class SyncPreflightController extends Notifier<SyncPreflightState> {
  SyncPreflightController(this.request);

  final JobEditorRequest request;

  late Completer<void> _closed;

  @override
  SyncPreflightState build() {
    final closed = Completer<void>();
    _closed = closed;
    ref.onDispose(() {
      if (!closed.isCompleted) closed.complete();
    });
    return const SyncPreflightState();
  }

  Future<void> run(SyncDraft spec) async {
    if (state.running) return;
    state = state.copyWith(running: true, clearError: true);
    try {
      final result = await ref
          .read(syncRepositoryProvider)
          .preflight(spec, jobId: request.duplicate ? '' : request.jobId ?? '');
      if (!ref.mounted) return;
      state = state.copyWith(running: false, checkedSpec: spec, result: result);
    } on GrpcError catch (e) {
      if (!ref.mounted) return;
      state = state.copyWith(
        running: false,
        errorText: e.message ?? 'The preflight could not run.',
      );
    } on StateError {
      if (!ref.mounted) return;
      state = state.copyWith(
        running: false,
        errorText: 'Core is not connected.',
      );
    }
  }

  void accept(SyncDraft spec) => state = state.copyWith(acceptedSpec: spec);

  /// False while a drop of [name] is already running.
  bool beginOrphanDrop(String name) {
    if (!ref.mounted || state.droppingOrphans.contains(name)) return false;
    state = state.copyWith(droppingOrphans: {...state.droppingOrphans, name});
    return true;
  }

  void endOrphanDrop(String name) {
    if (!ref.mounted) return;
    state = state.copyWith(
      droppingOrphans: {...state.droppingOrphans}..remove(name),
    );
  }

  /// Null when the editor closed first; closing it cancels the call.
  Future<DropOrphanResult?> requestOrphanDrop(
    String sourceConnectionId,
    String name, {
    bool confirmed = false,
    bool productionConfirmed = false,
    String sourceRevision = '',
    bool forgetMissing = false,
  }) async {
    if (!ref.mounted) return null;
    final repo = ref.read(syncRepositoryProvider);
    try {
      final result = await repo.dropOrphan(
        sourceConnectionId,
        name,
        confirmed: confirmed,
        productionConfirmed: productionConfirmed,
        sourceRevision: sourceRevision,
        forgetMissing: forgetMissing,
        cancelled: _closed.future,
      );
      return ref.mounted ? result : null;
    } on GrpcError catch (e) {
      if (!ref.mounted || e.code == StatusCode.cancelled) return null;
      rethrow;
    }
  }

  /// Applies only while [from] is still the preflight on screen.
  void forgetOrphan(String name, {required PreflightModel from}) {
    if (!ref.mounted || !identical(state.result, from)) return;
    state = state.copyWith(
      result: PreflightModel(
        checks: from.checks,
        orphans: [
          for (final o in from.orphans)
            if (o.name != name) o,
        ],
        willCreate: from.willCreate,
        error: from.error,
      ),
    );
  }

  void setNamespaces({String? source, String? target}) =>
      state = state.copyWith(
        sourceNamespace: source,
        targetNamespace: target,
        proposedOnce: false,
      );

  Future<List<TablePairConfig>?> proposeTables(SyncDraft spec) async {
    state = state.copyWith(loadingTables: true, clearError: true);
    try {
      final result = await ref
          .read(compareRepositoryProvider)
          .proposePairs(
            _side(spec.sourceConnectionId, state.sourceNamespace),
            _side(spec.targetConnectionId, state.targetNamespace),
          );
      if (!ref.mounted) return null;
      state = state.copyWith(
        loadingTables: false,
        refused: result.refused,
        proposedOnce: true,
      );
      return [
        for (final pair in result.pairs)
          pair.copyWith(
            source: _inSchema(pair.source, state.sourceNamespace),
            target: _inSchema(pair.target, state.targetNamespace),
          ),
      ];
    } on CompareFailure catch (e) {
      if (!ref.mounted) return null;
      state = state.copyWith(loadingTables: false, errorText: e.toString());
    } on GrpcError catch (e) {
      if (!ref.mounted) return null;
      state = state.copyWith(
        loadingTables: false,
        errorText: e.message ?? 'The tables could not be loaded.',
      );
    } on StateError {
      if (!ref.mounted) return null;
      state = state.copyWith(
        loadingTables: false,
        errorText: 'Core is not connected.',
      );
    }
    return null;
  }
}

CompareSideRef _side(String connectionId, String namespace) =>
    CompareSideRef(connectionId: connectionId, schema: namespace);

TableRefModel _inSchema(TableRefModel table, String schema) => schema.isEmpty
    ? table
    : TableRefModel(
        database: table.database,
        schema: schema,
        table: table.table,
      );
