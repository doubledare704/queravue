import 'dart:async';

import 'package:queravue/features/connections/domain/cancellation.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/transfer/data/transfer_repository.dart';
import 'package:queravue/features/transfer/domain/transfer_models.dart';

const allExportFormats = [
  TransferFormat.csv,
  TransferFormat.tsv,
  TransferFormat.json,
  TransferFormat.ndjson,
  TransferFormat.sql,
];

InferredFile inferredCsv({
  List<InferredColumn>? columns,
  List<ResultRow>? rows,
  List<String> warnings = const [],
  TransferFailure? failure,
}) => InferredFile(
  format: TransferFormat.csv,
  options: const FormatOptions(delimiter: ','),
  columns:
      columns ??
      const [
        InferredColumn(
          name: 'id',
          kind: ColumnKind.integer,
          suggestedType: 'bigint',
          nullable: false,
        ),
        InferredColumn(
          name: 'name',
          kind: ColumnKind.text,
          suggestedType: 'text',
          nullable: true,
        ),
        InferredColumn(
          name: 'joined',
          kind: ColumnKind.timestamptz,
          suggestedType: 'timestamptz',
          nullable: true,
        ),
      ],
  previewRows:
      rows ??
      [
        [1, 'Ada', DateTime.utc(2026, 1, 2)],
        [2, 'Grace', null],
      ],
  warnings: warnings,
  failure: failure,
);

class FakeTransferRepository implements TransferRepository {
  SupportedFormats formats = const SupportedFormats(
    importFormats: [
      TransferFormat.csv,
      TransferFormat.tsv,
      TransferFormat.json,
      TransferFormat.ndjson,
      TransferFormat.sql,
    ],
    exportFormats: allExportFormats,
  );
  List<String> fieldPaths = const [];
  InferredFile inferred = inferredCsv();
  Object? inferError;
  final inferCalls = <({TransferFormat? format, FormatOptions? options})>[];
  var inferredBytes = 0;

  final exportCalls = <({ExportSource source, ExportSettings settings})>[];
  // ignore: close_sinks
  StreamController<ExportEvent>? exportStream;
  List<ExportEvent> exportEvents = const [];
  Object? exportError;

  ImportPlan? importedPlan;
  var importedBytes = 0;
  var importedChunks = 0;
  var largestChunk = 0;
  List<ImportEvent> importEvents = const [];
  Object? importError;
  Completer<void>? importHold;

  Completer<void>? formatsGate;

  @override
  Future<SupportedFormats> listFormats() async {
    await formatsGate?.future;
    return formats;
  }

  @override
  Stream<ExportEvent> export(
    ExportSource source,
    ExportSettings settings,
    CancellationToken cancel,
  ) {
    exportCalls.add((source: source, settings: settings));
    final controller = exportStream;
    if (controller != null) {
      unawaited(
        cancel.whenCancelled.then((_) {
          controller
            ..addError(const OperationCancelled())
            ..close();
        }),
      );
      return controller.stream;
    }
    return () async* {
      for (final event in exportEvents) {
        yield event;
      }
      if (exportError != null) throw exportError!;
    }();
  }

  @override
  Future<List<String>> sampleFieldPaths({
    required String sessionId,
    required String database,
    required String collection,
  }) async => fieldPaths;

  @override
  Future<InferredFile> infer({
    required String sessionId,
    required String filename,
    required Stream<List<int>> bytes,
    TransferFormat? format,
    FormatOptions? options,
  }) async {
    inferCalls.add((format: format, options: options));
    inferredBytes = 0;
    await for (final chunk in bytes) {
      inferredBytes += chunk.length;
    }
    if (inferError != null) throw inferError!;
    return inferred;
  }

  @override
  Stream<ImportEvent> import(
    ImportPlan plan,
    Stream<List<int>> bytes,
    CancellationToken cancel,
  ) async* {
    importedPlan = plan;
    importedBytes = 0;
    importedChunks = 0;
    largestChunk = 0;
    await for (final chunk in bytes) {
      importedBytes += chunk.length;
      importedChunks++;
      if (chunk.length > largestChunk) largestChunk = chunk.length;
    }
    for (final event in importEvents) {
      yield event;
    }
    final hold = importHold;
    if (hold != null) {
      await Future.any([hold.future, cancel.whenCancelled]);
      if (cancel.isCancelled) throw const OperationCancelled();
    }
    if (importError != null) throw importError!;
  }
}
