import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/domain/cancellation.dart';
import '../../documents/application/document_tab_controller.dart'
    show kCancelDelay;
import '../data/transfer_files.dart';
import '../data/transfer_repository.dart';
import '../domain/transfer_models.dart';

enum ExportPhase { configuring, running, done }

@immutable
class ExportState {
  const ExportState({
    this.phase = ExportPhase.configuring,
    this.formats = const [],
    this.formatsLoaded = false,
    this.settings = const ExportSettings(format: TransferFormat.csv),
    this.samplePaths = const [],
    this.pathsLoading = false,
    this.rows = 0,
    this.bytes = 0,
    this.cancelVisible = false,
    this.failure,
    this.cancelled = false,
    this.completed,
    this.destinationName = '',
  });

  final ExportPhase phase;
  final List<TransferFormat> formats;
  final bool formatsLoaded;
  final ExportSettings settings;
  final List<String> samplePaths;
  final bool pathsLoading;
  final int rows;
  final int bytes;
  final bool cancelVisible;
  final TransferFailure? failure;
  final bool cancelled;
  final ExportCompleted? completed;
  final String destinationName;

  bool get running => phase == ExportPhase.running;
  bool get succeeded => phase == ExportPhase.done && completed != null;

  bool get needsFieldPaths =>
      settings.format.isDelimited || settings.format == TransferFormat.parquet;

  ExportState copyWith({
    ExportPhase? phase,
    List<TransferFormat>? formats,
    bool? formatsLoaded,
    ExportSettings? settings,
    List<String>? samplePaths,
    bool? pathsLoading,
    int? rows,
    int? bytes,
    bool? cancelVisible,
    TransferFailure? failure,
    bool clearFailure = false,
    bool? cancelled,
    ExportCompleted? completed,
    String? destinationName,
  }) => ExportState(
    phase: phase ?? this.phase,
    formats: formats ?? this.formats,
    formatsLoaded: formatsLoaded ?? this.formatsLoaded,
    settings: settings ?? this.settings,
    samplePaths: samplePaths ?? this.samplePaths,
    pathsLoading: pathsLoading ?? this.pathsLoading,
    rows: rows ?? this.rows,
    bytes: bytes ?? this.bytes,
    cancelVisible: cancelVisible ?? this.cancelVisible,
    failure: clearFailure ? null : (failure ?? this.failure),
    cancelled: cancelled ?? this.cancelled,
    completed: completed ?? this.completed,
    destinationName: destinationName ?? this.destinationName,
  );
}

final exportControllerProvider = NotifierProvider.autoDispose
    .family<ExportController, ExportState, ExportSource>(ExportController.new);

class ExportController extends Notifier<ExportState> {
  ExportController(this.source);

  final ExportSource source;
  late TransferRepository _repository;
  CancellationToken? _operation;
  Timer? _cancelReveal;

  @override
  ExportState build() {
    _repository = ref.watch(transferRepositoryProvider);
    ref.onDispose(() {
      _operation?.cancel();
      _cancelReveal?.cancel();
    });
    scheduleMicrotask(() {
      if (ref.mounted) unawaited(_load());
    });
    return const ExportState();
  }

  Future<void> _load() async {
    try {
      final supported = await _repository.listFormats();
      if (!ref.mounted) return;
      final formats = [
        for (final format in supported.exportFormats)
          if (_offers(format)) format,
      ];
      state = state.copyWith(
        formats: formats,
        formatsLoaded: true,
        settings: ExportSettings(
          format: formats.contains(state.settings.format)
              ? state.settings.format
              : (formats.firstOrNull ?? state.settings.format),
          options: state.settings.options,
        ),
      );
    } on TransferFailure catch (failure) {
      if (ref.mounted) {
        state = state.copyWith(formatsLoaded: true, failure: failure);
      }
      return;
    }
    if (source is CollectionExportSource) await _loadSamplePaths();
  }

  bool _offers(TransferFormat format) =>
      !(source is CollectionExportSource && format == TransferFormat.sql);

  Future<void> _loadSamplePaths() async {
    final collection = source as CollectionExportSource;
    state = state.copyWith(pathsLoading: true);
    try {
      final paths = await _repository.sampleFieldPaths(
        sessionId: collection.sessionId,
        database: collection.database,
        collection: collection.collection,
      );
      if (!ref.mounted) return;
      state = state.copyWith(
        samplePaths: paths,
        pathsLoading: false,
        settings: ExportSettings(
          format: state.settings.format,
          options: state.settings.options,
          fieldPaths: paths.take(8).toList(),
        ),
      );
    } on TransferFailure catch (failure) {
      if (ref.mounted) {
        state = state.copyWith(pathsLoading: false, failure: failure);
      }
    }
  }

  void selectFormat(TransferFormat format) {
    if (state.running) return;
    state = state.copyWith(
      settings: ExportSettings(
        format: format,
        options: state.settings.options,
        fieldPaths: state.settings.fieldPaths,
      ),
      clearFailure: true,
    );
  }

  void updateOptions(FormatOptions options) {
    if (state.running) return;
    state = state.copyWith(
      settings: ExportSettings(
        format: state.settings.format,
        options: options,
        fieldPaths: state.settings.fieldPaths,
      ),
    );
  }

  void setFieldPaths(List<String> paths) {
    if (state.running) return;
    state = state.copyWith(
      settings: ExportSettings(
        format: state.settings.format,
        options: state.settings.options,
        fieldPaths: paths,
      ),
    );
  }

  bool get canStart {
    final current = state;
    if (current.running || !current.formatsLoaded || current.formats.isEmpty) {
      return false;
    }
    final needsPaths =
        source is CollectionExportSource && current.needsFieldPaths;
    return !needsPaths || current.settings.fieldPaths.isNotEmpty;
  }

  String get suggestedFileName {
    final base = source.title.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '_');
    return '${base.isEmpty ? 'export' : base}.${state.settings.format.extension}';
  }

  Future<void> start(File destination) async {
    if (!canStart) return;
    final cancel = _operation = CancellationToken();
    state = state.copyWith(
      phase: ExportPhase.running,
      rows: 0,
      bytes: 0,
      cancelVisible: false,
      cancelled: false,
      clearFailure: true,
      destinationName: destination.uri.pathSegments.last,
    );
    _cancelReveal?.cancel();
    _cancelReveal = Timer(kCancelDelay, () {
      if (ref.mounted && identical(_operation, cancel) && state.running) {
        state = state.copyWith(cancelVisible: true);
      }
    });
    try {
      final completed = await saveExport(
        destination,
        _repository.export(source, state.settings, cancel),
        cancel,
        (progress) {
          if (ref.mounted && identical(_operation, cancel)) {
            state = state.copyWith(rows: progress.rows, bytes: progress.bytes);
          }
        },
      );
      _finish(
        cancel,
        state.copyWith(
          phase: ExportPhase.done,
          completed: completed,
          rows: completed.rows,
          bytes: completed.bytes,
        ),
      );
    } on OperationCancelled {
      _finish(cancel, state.copyWith(phase: ExportPhase.done, cancelled: true));
    } on TransferFailure catch (failure) {
      _finish(
        cancel,
        state.copyWith(
          phase: failure.kind == TransferFailureKind.canceled
              ? ExportPhase.done
              : ExportPhase.configuring,
          failure: failure,
          cancelled: failure.kind == TransferFailureKind.canceled,
        ),
      );
    } on FileSystemException catch (error) {
      _finish(
        cancel,
        state.copyWith(
          phase: ExportPhase.configuring,
          failure: TransferFailure(TransferFailureKind.server, error.message),
        ),
      );
    }
  }

  void _finish(CancellationToken cancel, ExportState next) {
    if (!ref.mounted || !identical(_operation, cancel)) return;
    _cancelReveal?.cancel();
    _operation = null;
    state = next.copyWith(cancelVisible: false);
  }

  void cancel() => _operation?.cancel();
}
