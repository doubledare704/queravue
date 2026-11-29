import 'package:flutter/foundation.dart';

import '../../editor/domain/query_models.dart';
import '../../designer/domain/design_models.dart';
import '../../schema/domain/schema_models.dart';
import '../domain/transfer_models.dart';
import 'transfer_capabilities.dart';

sealed class ImportOrigin {
  const ImportOrigin();
}

class TableOrigin extends ImportOrigin {
  const TableOrigin(this.table);

  final TableRef table;
}

class CollectionOrigin extends ImportOrigin {
  const CollectionOrigin({required this.database, required this.collection});

  final String database;
  final String collection;
}

class NamespaceOrigin extends ImportOrigin {
  const NamespaceOrigin({
    required this.database,
    this.schema = '',
    this.documents = false,
  });

  final String database;
  final String schema;
  final bool documents;
}

@immutable
class ImportContext {
  const ImportContext({
    required this.connectionId,
    required this.sessionId,
    required this.origin,
    required this.capabilities,
    this.production = false,
  });

  final String connectionId;
  final String sessionId;
  final ImportOrigin origin;
  final TransferCapabilities capabilities;
  final bool production;
}

enum ImportTargetKind {
  existingTable('Existing table'),
  newTable('New table'),
  collection('Collection');

  const ImportTargetKind(this.label);

  final String label;
}

enum ImportStep { file, target, review, running, report }

@immutable
class ImportColumnPlan {
  const ImportColumnPlan({
    required this.sourceIndex,
    required this.sourceName,
    required this.kind,
    required this.targetName,
    this.include = true,
    this.typeName = '',
    this.suggestedType = '',
    this.nullable = true,
  });

  final int sourceIndex;
  final String sourceName;
  final ColumnKind kind;
  final String targetName;
  final bool include;
  final String typeName;
  final String suggestedType;
  final bool nullable;

  ColumnKind get destinationKind =>
      typeName.trim() == suggestedType ? kind : ColumnKind.unknown;

  ImportColumnPlan copyWith({
    String? targetName,
    bool? include,
    String? typeName,
    bool? nullable,
  }) => ImportColumnPlan(
    sourceIndex: sourceIndex,
    sourceName: sourceName,
    kind: kind,
    targetName: targetName ?? this.targetName,
    include: include ?? this.include,
    typeName: typeName ?? this.typeName,
    suggestedType: suggestedType,
    nullable: nullable ?? this.nullable,
  );
}

@immutable
class ImportState {
  const ImportState({
    this.step = ImportStep.file,
    this.supported = const SupportedFormats(),
    this.fileName = '',
    this.fileBytes = 0,
    this.inferring = false,
    this.inferred,
    this.failure,
    this.format = TransferFormat.csv,
    this.options = const FormatOptions(),
    this.targetKind = ImportTargetKind.existingTable,
    this.targetTable,
    this.targetColumns = const [],
    this.newTableName = '',
    this.collectionName = '',
    this.columns = const [],
    this.errorPolicy = ImportErrorPolicy.stop,
    this.maxRowErrors = 1000,
    this.confirmedProduction = false,
    this.ddlPreview,
    this.ddlError,
    this.ddlLoading = false,
    this.rowsCommitted = 0,
    this.bytesRead = 0,
    this.cancelVisible = false,
    this.cancelled = false,
    this.summary,
    this.runFailure,
  });

  final ImportStep step;
  final SupportedFormats supported;
  final String fileName;
  final int fileBytes;
  final bool inferring;
  final InferredFile? inferred;
  final TransferFailure? failure;
  final TransferFormat format;
  final FormatOptions options;
  final ImportTargetKind targetKind;
  final TableRef? targetTable;
  final List<ColumnDetails> targetColumns;
  final String newTableName;
  final String collectionName;
  final List<ImportColumnPlan> columns;
  final ImportErrorPolicy errorPolicy;
  final int maxRowErrors;
  final bool confirmedProduction;
  final DdlPreview? ddlPreview;
  final String? ddlError;
  final bool ddlLoading;
  final int rowsCommitted;
  final int bytesRead;
  final bool cancelVisible;
  final bool cancelled;
  final ImportSummary? summary;
  final TransferFailure? runFailure;

  bool get hasFile => fileName.isNotEmpty;
  bool get isScript => format == TransferFormat.sql;
  bool get running => step == ImportStep.running;
  bool get hasColumns => inferred?.hasColumns ?? false;

  int get committed => summary?.rowsCommitted ?? rowsCommitted;

  ImportState copyWith({
    ImportStep? step,
    SupportedFormats? supported,
    String? fileName,
    int? fileBytes,
    bool? inferring,
    InferredFile? inferred,
    TransferFailure? failure,
    bool clearFailure = false,
    TransferFormat? format,
    FormatOptions? options,
    ImportTargetKind? targetKind,
    TableRef? targetTable,
    List<ColumnDetails>? targetColumns,
    String? newTableName,
    String? collectionName,
    List<ImportColumnPlan>? columns,
    ImportErrorPolicy? errorPolicy,
    int? maxRowErrors,
    bool? confirmedProduction,
    DdlPreview? ddlPreview,
    String? ddlError,
    bool clearDdl = false,
    bool? ddlLoading,
    int? rowsCommitted,
    int? bytesRead,
    bool? cancelVisible,
    bool? cancelled,
    ImportSummary? summary,
    TransferFailure? runFailure,
    bool clearRun = false,
  }) => ImportState(
    step: step ?? this.step,
    supported: supported ?? this.supported,
    fileName: fileName ?? this.fileName,
    fileBytes: fileBytes ?? this.fileBytes,
    inferring: inferring ?? this.inferring,
    inferred: inferred ?? this.inferred,
    failure: clearFailure ? null : (failure ?? this.failure),
    format: format ?? this.format,
    options: options ?? this.options,
    targetKind: targetKind ?? this.targetKind,
    targetTable: targetTable ?? this.targetTable,
    targetColumns: targetColumns ?? this.targetColumns,
    newTableName: newTableName ?? this.newTableName,
    collectionName: collectionName ?? this.collectionName,
    columns: columns ?? this.columns,
    errorPolicy: errorPolicy ?? this.errorPolicy,
    maxRowErrors: maxRowErrors ?? this.maxRowErrors,
    confirmedProduction: confirmedProduction ?? this.confirmedProduction,
    ddlPreview: clearDdl ? null : (ddlPreview ?? this.ddlPreview),
    ddlError: clearDdl ? null : (ddlError ?? this.ddlError),
    ddlLoading: ddlLoading ?? this.ddlLoading,
    rowsCommitted: clearRun ? 0 : (rowsCommitted ?? this.rowsCommitted),
    bytesRead: clearRun ? 0 : (bytesRead ?? this.bytesRead),
    cancelVisible: cancelVisible ?? this.cancelVisible,
    cancelled: clearRun ? false : (cancelled ?? this.cancelled),
    summary: clearRun ? null : (summary ?? this.summary),
    runFailure: clearRun ? null : (runFailure ?? this.runFailure),
  );
}
