import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/document.pb.dart' as doc;
import '../../../core_client/gen/queravue/v1/query.pb.dart' as qpb;
import '../../../core_client/gen/queravue/v1/schema.pb.dart' as spb;
import '../../../core_client/gen/queravue/v1/transfer.pb.dart' as pb;
import '../../connections/domain/cancellation.dart';
import '../../editor/data/query_repository.dart'
    show columnFromProto, rowFromProto;
import '../../editor/domain/query_models.dart';
import '../../table_view/data/table_repository.dart' show GrpcTableRepository;
import '../domain/transfer_models.dart';

abstract interface class TransferRepository {
  Future<SupportedFormats> listFormats();

  Stream<ExportEvent> export(
    ExportSource source,
    ExportSettings settings,
    CancellationToken cancel,
  );

  Future<List<String>> sampleFieldPaths({
    required String sessionId,
    required String database,
    required String collection,
  });

  Future<InferredFile> infer({
    required String sessionId,
    required String filename,
    required Stream<List<int>> bytes,
    TransferFormat? format,
    FormatOptions? options,
  });

  Stream<ImportEvent> import(
    ImportPlan plan,
    Stream<List<int>> bytes,
    CancellationToken cancel,
  );
}

final transferRepositoryProvider = Provider<TransferRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcTransferRepository(() => supervisor.connection);
});

class GrpcTransferRepository implements TransferRepository {
  GrpcTransferRepository(this._connection);

  final CoreConnection? Function() _connection;

  static final _options = CallOptions(timeout: const Duration(seconds: 60));
  static final _inferOptions = CallOptions(timeout: const Duration(minutes: 2));

  CoreConnection get _conn =>
      _connection() ?? (throw StateError('Core is not connected'));

  @override
  Future<SupportedFormats> listFormats() async {
    final pb.ListFormatsResponse response;
    try {
      response = await _conn.transferService.listFormats(
        pb.ListFormatsRequest(),
        options: _options,
      );
    } on GrpcError catch (error) {
      throw _grpcFailure(error);
    }
    return SupportedFormats(
      importFormats: _formats(response.importFormats),
      exportFormats: _formats(response.exportFormats),
    );
  }

  @override
  Stream<ExportEvent> export(
    ExportSource source,
    ExportSettings settings,
    CancellationToken cancel,
  ) async* {
    if (cancel.isCancelled) throw const OperationCancelled();
    final call = _startExport(source, settings);
    var active = true;
    unawaited(
      cancel.whenCancelled.then((_) async {
        if (active) await call.cancel();
      }),
    );
    try {
      await for (final event in call.events) {
        if (cancel.isCancelled) throw const OperationCancelled();
        final mapped = _exportEvent(event);
        if (mapped != null) yield mapped;
      }
      if (cancel.isCancelled) throw const OperationCancelled();
    } on GrpcError catch (error) {
      if (cancel.isCancelled && error.code == StatusCode.cancelled) {
        throw const OperationCancelled();
      }
      throw _grpcFailure(error);
    } finally {
      active = false;
    }
  }

  ({Stream<pb.ExportEvent> events, Future<void> Function() cancel})
  _startExport(ExportSource source, ExportSettings settings) {
    final options = pb.ExportOptions(
      format: _protoFormat(settings.format),
      formatOptions: _protoOptions(settings.options),
    );
    switch (source) {
      case ResultExportSource():
        final call = _conn.transferService.exportResult(
          pb.ExportResultRequest(
            resultId: source.resultId,
            columnIndices: source.columnIndices,
            options: options,
          ),
        );
        return (events: call.map((r) => r.event), cancel: call.cancel);
      case TableExportSource():
        final call = _conn.transferService.exportTable(
          pb.ExportTableRequest(
            sessionId: source.sessionId,
            table: spb.TableRef(
              database: source.table.database,
              schema: source.table.schema,
              table: source.table.table,
            ),
            columns: source.columns,
            filter: GrpcTableRepository.tableFilterToProto(source.filter),
            sort: [
              for (final clause in source.sort)
                GrpcTableRepository.sortClauseToProto(clause),
            ],
            options: options,
          ),
        );
        return (events: call.map((r) => r.event), cancel: call.cancel);
      case CollectionExportSource():
        final call = _conn.transferService.exportCollection(
          pb.ExportCollectionRequest(
            sessionId: source.sessionId,
            collection: pb.CollectionRef(
              database: source.database,
              collection: source.collection,
            ),
            filterEjson: source.filterEjson,
            projectionEjson: source.projectionEjson,
            sortEjson: source.sortEjson,
            fieldPaths: settings.fieldPaths,
            options: options,
          ),
        );
        return (events: call.map((r) => r.event), cancel: call.cancel);
    }
  }

  ExportEvent? _exportEvent(pb.ExportEvent event) {
    switch (event.whichEvent()) {
      case pb.ExportEvent_Event.header:
        return ExportStarted(event.header.suggestedFilename);
      case pb.ExportEvent_Event.chunk:
        return ExportChunk(Uint8List.fromList(event.chunk));
      case pb.ExportEvent_Event.progress:
        return ExportProgressed(
          rows: event.progress.rows.toInt(),
          bytes: event.progress.bytes.toInt(),
        );
      case pb.ExportEvent_Event.summary:
        return ExportCompleted(
          rows: event.summary.rows.toInt(),
          bytes: event.summary.bytes.toInt(),
        );
      case pb.ExportEvent_Event.error:
        throw _failure(event.error);
      case pb.ExportEvent_Event.notSet:
        return null;
    }
  }

  @override
  Future<List<String>> sampleFieldPaths({
    required String sessionId,
    required String database,
    required String collection,
  }) async {
    final doc.SampleFieldPathsResponse response;
    try {
      response = await _conn.documentService.sampleFieldPaths(
        doc.SampleFieldPathsRequest(
          sessionId: sessionId,
          database: database,
          collection: collection,
        ),
        options: _options,
      );
    } on GrpcError catch (error) {
      throw _grpcFailure(error);
    }
    if (response.hasError()) {
      throw TransferFailure(TransferFailureKind.server, response.error.message);
    }
    return [for (final stat in response.paths) stat.path];
  }

  @override
  Future<InferredFile> infer({
    required String sessionId,
    required String filename,
    required Stream<List<int>> bytes,
    TransferFormat? format,
    FormatOptions? options,
  }) async {
    Stream<pb.InferImportRequest> requests() async* {
      yield pb.InferImportRequest(
        header: pb.InferImportHeader(
          sessionId: sessionId,
          filename: filename,
          format: format == null ? null : _protoFormat(format),
          formatOptions: options == null ? null : _protoOptions(options),
        ),
      );
      yield* bytes.map((chunk) => pb.InferImportRequest(chunk: chunk));
    }

    final pb.InferImportResponse response;
    try {
      response = await _conn.transferService.inferImport(
        requests(),
        options: _inferOptions,
      );
    } on GrpcError catch (error) {
      throw _grpcFailure(error);
    }
    return _inferred(response);
  }

  InferredFile _inferred(pb.InferImportResponse response) => InferredFile(
    format: _format(response.format) ?? TransferFormat.csv,
    options: _formatOptionsOf(response.formatOptions),
    columns: [
      for (final column in response.columns)
        InferredColumn(
          name: column.name,
          kind: columnFromProto(qpb.Column(kind: column.inferredKind)).kind,
          suggestedType: column.suggestedTypeName,
          nullable: column.nullable,
        ),
    ],
    previewRows: [
      for (final row in response.previewRows.rows) rowFromProto(row),
    ],
    previewDocuments: response.previewDocumentsEjson,
    warnings: response.warnings,
    failure: response.hasError() ? _failure(response.error) : null,
  );

  @override
  Stream<ImportEvent> import(
    ImportPlan plan,
    Stream<List<int>> bytes,
    CancellationToken cancel,
  ) async* {
    Stream<pb.ImportRequest> requests() async* {
      yield pb.ImportRequest(header: _importHeader(plan));
      yield* bytes.map((chunk) {
        if (chunk.length > transferChunkBytes) {
          throw ArgumentError('Import chunks must be at most 1 MiB');
        }
        return pb.ImportRequest(chunk: chunk);
      });
    }

    try {
      await for (final response in _conn.importFile(requests(), cancel)) {
        final event = _importEvent(response);
        if (event != null) yield event;
      }
    } on GrpcError catch (error) {
      if (cancel.isCancelled && error.code == StatusCode.cancelled) {
        throw const OperationCancelled();
      }
      throw _grpcFailure(error);
    }
  }

  pb.ImportHeader _importHeader(ImportPlan plan) {
    final header = pb.ImportHeader(
      sessionId: plan.sessionId,
      format: _protoFormat(plan.format),
      formatOptions: _protoOptions(plan.options),
      mappings: [
        for (final mapping in plan.mappings)
          pb.ColumnMapping(
            sourceIndex: mapping.sourceIndex,
            targetColumn: mapping.targetColumn,
          ),
      ],
      errorPolicy: switch (plan.errorPolicy) {
        ImportErrorPolicy.stop => pb.ImportErrorPolicy.IMPORT_ERROR_POLICY_STOP,
        ImportErrorPolicy.skip => pb.ImportErrorPolicy.IMPORT_ERROR_POLICY_SKIP,
      },
      maxRowErrors: plan.maxRowErrors,
      confirmed: plan.confirmed,
    );
    switch (plan.target) {
      case ExistingTableTarget(:final table):
        header.existingTable = _protoTable(
          table.database,
          table.schema,
          table.table,
        );
      case NewTableTarget(:final table, :final columns):
        header.newTable = pb.NewTable(
          table: _protoTable(table.database, table.schema, table.table),
          columns: [
            for (final column in columns)
              spb.ColumnDetails(
                name: column.name,
                typeName: column.typeName,
                kind: _protoKind(column.kind),
                nullable: column.nullable,
              ),
          ],
        );
      case CollectionTarget(:final database, :final collection):
        header.collection = pb.CollectionRef(
          database: database,
          collection: collection,
        );
      case null:
        break;
    }
    return header;
  }

  ImportEvent? _importEvent(pb.ImportResponse response) {
    switch (response.whichEvent()) {
      case pb.ImportResponse_Event.progress:
        return ImportProgressed(
          rowsCommitted: response.progress.rowsCommitted.toInt(),
          bytesRead: response.progress.bytesRead.toInt(),
        );
      case pb.ImportResponse_Event.summary:
        final summary = response.summary;
        return ImportFinished(
          ImportSummary(
            rowsCommitted: summary.rowsCommitted.toInt(),
            rowsSkipped: summary.rowsSkipped.toInt(),
            ddl: summary.ddl,
            rowErrors: [
              for (final error in summary.rowErrors)
                ImportRowError(
                  line: error.line.toInt(),
                  column: error.column,
                  message: error.message,
                ),
            ],
          ),
        );
      case pb.ImportResponse_Event.error:
        return ImportFailed(_failure(response.error));
      case pb.ImportResponse_Event.notSet:
        return null;
    }
  }
}

spb.TableRef _protoTable(String database, String schema, String table) =>
    spb.TableRef(database: database, schema: schema, table: table);

pb.TransferFormat _protoFormat(TransferFormat format) => switch (format) {
  TransferFormat.csv => pb.TransferFormat.TRANSFER_FORMAT_CSV,
  TransferFormat.tsv => pb.TransferFormat.TRANSFER_FORMAT_TSV,
  TransferFormat.json => pb.TransferFormat.TRANSFER_FORMAT_JSON,
  TransferFormat.ndjson => pb.TransferFormat.TRANSFER_FORMAT_NDJSON,
  TransferFormat.sql => pb.TransferFormat.TRANSFER_FORMAT_SQL,
  TransferFormat.parquet => pb.TransferFormat.TRANSFER_FORMAT_PARQUET,
};

TransferFormat? _format(pb.TransferFormat format) => switch (format) {
  pb.TransferFormat.TRANSFER_FORMAT_CSV => TransferFormat.csv,
  pb.TransferFormat.TRANSFER_FORMAT_TSV => TransferFormat.tsv,
  pb.TransferFormat.TRANSFER_FORMAT_JSON => TransferFormat.json,
  pb.TransferFormat.TRANSFER_FORMAT_NDJSON => TransferFormat.ndjson,
  pb.TransferFormat.TRANSFER_FORMAT_SQL => TransferFormat.sql,
  pb.TransferFormat.TRANSFER_FORMAT_PARQUET => TransferFormat.parquet,
  _ => null,
};

List<TransferFormat> _formats(List<pb.TransferFormat> formats) => [
  for (final format in formats) ?_format(format),
];

pb.TransferFormatOptions _protoOptions(FormatOptions options) =>
    pb.TransferFormatOptions(
      delimiter: options.delimiter,
      quote: options.quote,
      header: options.header,
      nullText: options.nullText,
      jsonFlavor: switch (options.jsonFlavor) {
        JsonFlavor.relaxed => pb.JsonFlavor.JSON_FLAVOR_RELAXED,
        JsonFlavor.canonical => pb.JsonFlavor.JSON_FLAVOR_CANONICAL,
      },
      sqlIncludeDdl: options.sqlIncludeDdl,
      sqlTargetTable: options.sqlTargetTable,
    );

FormatOptions _formatOptionsOf(pb.TransferFormatOptions options) =>
    FormatOptions(
      delimiter: options.delimiter,
      quote: options.quote,
      header: options.header,
      nullText: options.nullText,
      jsonFlavor: options.jsonFlavor == pb.JsonFlavor.JSON_FLAVOR_CANONICAL
          ? JsonFlavor.canonical
          : JsonFlavor.relaxed,
      sqlIncludeDdl: options.sqlIncludeDdl,
      sqlTargetTable: options.sqlTargetTable,
    );

qpb.ValueKind _protoKind(ColumnKind kind) => switch (kind) {
  ColumnKind.boolean => qpb.ValueKind.VALUE_KIND_BOOL,
  ColumnKind.integer => qpb.ValueKind.VALUE_KIND_INT,
  ColumnKind.float => qpb.ValueKind.VALUE_KIND_FLOAT,
  ColumnKind.decimal => qpb.ValueKind.VALUE_KIND_DECIMAL,
  ColumnKind.text => qpb.ValueKind.VALUE_KIND_TEXT,
  ColumnKind.bytes => qpb.ValueKind.VALUE_KIND_BYTES,
  ColumnKind.timestamptz => qpb.ValueKind.VALUE_KIND_TIMESTAMPTZ,
  ColumnKind.json => qpb.ValueKind.VALUE_KIND_JSON,
  ColumnKind.uuid => qpb.ValueKind.VALUE_KIND_UUID,
  ColumnKind.array => qpb.ValueKind.VALUE_KIND_ARRAY,
  ColumnKind.unknown => qpb.ValueKind.VALUE_KIND_UNSPECIFIED,
};

TransferFailure _failure(
  pb.TransferError error,
) => TransferFailure(switch (error.kind) {
  pb.TransferErrorKind.TRANSFER_ERROR_KIND_PARSE => TransferFailureKind.parse,
  pb.TransferErrorKind.TRANSFER_ERROR_KIND_MAPPING =>
    TransferFailureKind.mapping,
  pb.TransferErrorKind.TRANSFER_ERROR_KIND_CONSTRAINT =>
    TransferFailureKind.constraint,
  pb.TransferErrorKind.TRANSFER_ERROR_KIND_CONFIRMATION_REQUIRED =>
    TransferFailureKind.confirmationRequired,
  pb.TransferErrorKind.TRANSFER_ERROR_KIND_AUTH => TransferFailureKind.auth,
  pb.TransferErrorKind.TRANSFER_ERROR_KIND_NETWORK =>
    TransferFailureKind.network,
  pb.TransferErrorKind.TRANSFER_ERROR_KIND_TIMEOUT =>
    TransferFailureKind.timeout,
  pb.TransferErrorKind.TRANSFER_ERROR_KIND_CANCELED =>
    TransferFailureKind.canceled,
  pb.TransferErrorKind.TRANSFER_ERROR_KIND_UNSUPPORTED =>
    TransferFailureKind.unsupported,
  pb.TransferErrorKind.TRANSFER_ERROR_KIND_SERVER => TransferFailureKind.server,
  _ => TransferFailureKind.unspecified,
}, error.message);

TransferFailure _grpcFailure(GrpcError error) {
  final kind = switch (error.code) {
    StatusCode.unauthenticated ||
    StatusCode.permissionDenied => TransferFailureKind.auth,
    StatusCode.invalidArgument => TransferFailureKind.parse,
    StatusCode.failedPrecondition ||
    StatusCode.unimplemented => TransferFailureKind.unsupported,
    StatusCode.deadlineExceeded => TransferFailureKind.timeout,
    StatusCode.unavailable => TransferFailureKind.network,
    StatusCode.cancelled => TransferFailureKind.canceled,
    _ => TransferFailureKind.server,
  };
  final message = error.message;
  return TransferFailure(
    kind,
    message != null && message.isNotEmpty ? message : error.codeName,
  );
}

pb.TransferFormat transferFormatToProto(TransferFormat format) =>
    _protoFormat(format);

TransferFormat? transferFormatFromProto(pb.TransferFormat format) =>
    _format(format);

pb.TransferFormatOptions formatOptionsToProto(FormatOptions options) =>
    _protoOptions(options);

FormatOptions formatOptionsFromProto(pb.TransferFormatOptions options) =>
    _formatOptionsOf(options);

qpb.ValueKind columnKindToProto(ColumnKind kind) => _protoKind(kind);
