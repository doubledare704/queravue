import 'package:flutter/foundation.dart';

import '../../editor/domain/query_models.dart';
import '../../schema/domain/schema_models.dart';
import '../../table_view/domain/table_models.dart';

const int transferChunkBytes = 1 << 20;
const int inferSampleBytes = 4 << 20;
const int parquetInferMaxBytes = 512 << 20;

enum TransferFormat {
  csv('CSV', 'csv'),
  tsv('TSV', 'tsv'),
  json('JSON', 'json'),
  ndjson('NDJSON', 'ndjson'),
  sql('SQL', 'sql'),
  parquet('Parquet', 'parquet');

  const TransferFormat(this.label, this.extension);

  final String label;
  final String extension;

  bool get isDelimited => this == csv || this == tsv;
  bool get isJson => this == json || this == ndjson;
}

enum JsonFlavor {
  relaxed('Relaxed'),
  canonical('Canonical');

  const JsonFlavor(this.label);

  final String label;
}

@immutable
class FormatOptions {
  const FormatOptions({
    this.delimiter = '',
    this.quote = '',
    this.header = true,
    this.nullText = '',
    this.jsonFlavor = JsonFlavor.relaxed,
    this.sqlIncludeDdl = false,
    this.sqlTargetTable = '',
  });

  final String delimiter;
  final String quote;
  final bool header;
  final String nullText;
  final JsonFlavor jsonFlavor;
  final bool sqlIncludeDdl;
  final String sqlTargetTable;

  FormatOptions copyWith({
    String? delimiter,
    String? quote,
    bool? header,
    String? nullText,
    JsonFlavor? jsonFlavor,
    bool? sqlIncludeDdl,
    String? sqlTargetTable,
  }) => FormatOptions(
    delimiter: delimiter ?? this.delimiter,
    quote: quote ?? this.quote,
    header: header ?? this.header,
    nullText: nullText ?? this.nullText,
    jsonFlavor: jsonFlavor ?? this.jsonFlavor,
    sqlIncludeDdl: sqlIncludeDdl ?? this.sqlIncludeDdl,
    sqlTargetTable: sqlTargetTable ?? this.sqlTargetTable,
  );

  @override
  bool operator ==(Object other) =>
      other is FormatOptions &&
      other.delimiter == delimiter &&
      other.quote == quote &&
      other.header == header &&
      other.nullText == nullText &&
      other.jsonFlavor == jsonFlavor &&
      other.sqlIncludeDdl == sqlIncludeDdl &&
      other.sqlTargetTable == sqlTargetTable;

  @override
  int get hashCode => Object.hash(
    delimiter,
    quote,
    header,
    nullText,
    jsonFlavor,
    sqlIncludeDdl,
    sqlTargetTable,
  );
}

@immutable
class SupportedFormats {
  const SupportedFormats({
    this.importFormats = const [],
    this.exportFormats = const [],
  });

  final List<TransferFormat> importFormats;
  final List<TransferFormat> exportFormats;
}

enum TransferFailureKind {
  unspecified,
  parse,
  mapping,
  constraint,
  confirmationRequired,
  auth,
  network,
  timeout,
  canceled,
  unsupported,
  server,
}

class TransferFailure implements Exception {
  const TransferFailure(this.kind, this.message);

  final TransferFailureKind kind;
  final String message;

  @override
  String toString() => message;
}

sealed class ExportSource {
  const ExportSource({required this.title});

  final String title;
}

class ResultExportSource extends ExportSource {
  const ResultExportSource({
    required super.title,
    required this.resultId,
    this.columnIndices = const [],
  });

  final String resultId;
  final List<int> columnIndices;
}

class TableExportSource extends ExportSource {
  const TableExportSource({
    required super.title,
    required this.sessionId,
    this.connectionId = '',
    required this.table,
    this.columns = const [],
    this.filter = const TableFilter(),
    this.sort = const [],
  });

  final String sessionId;
  final String connectionId;
  final TableRef table;
  final List<String> columns;
  final TableFilter filter;
  final List<SortClause> sort;
}

class CollectionExportSource extends ExportSource {
  const CollectionExportSource({
    required super.title,
    required this.sessionId,
    this.connectionId = '',
    required this.database,
    required this.collection,
    this.filterEjson = '',
    this.projectionEjson = '',
    this.sortEjson = '',
  });

  final String sessionId;
  final String connectionId;
  final String database;
  final String collection;
  final String filterEjson;
  final String projectionEjson;
  final String sortEjson;
}

@immutable
class ExportSettings {
  const ExportSettings({
    required this.format,
    this.options = const FormatOptions(),
    this.fieldPaths = const [],
  });

  final TransferFormat format;
  final FormatOptions options;
  final List<String> fieldPaths;
}

sealed class ExportEvent {
  const ExportEvent();
}

class ExportStarted extends ExportEvent {
  const ExportStarted(this.suggestedFilename);

  final String suggestedFilename;
}

class ExportChunk extends ExportEvent {
  const ExportChunk(this.bytes);

  final Uint8List bytes;
}

class ExportProgressed extends ExportEvent {
  const ExportProgressed({required this.rows, required this.bytes});

  final int rows;
  final int bytes;
}

class ExportCompleted extends ExportEvent {
  const ExportCompleted({required this.rows, required this.bytes});

  final int rows;
  final int bytes;
}

@immutable
class InferredColumn {
  const InferredColumn({
    required this.name,
    required this.kind,
    required this.suggestedType,
    required this.nullable,
  });

  final String name;
  final ColumnKind kind;
  final String suggestedType;
  final bool nullable;
}

@immutable
class InferredFile {
  const InferredFile({
    required this.format,
    required this.options,
    this.columns = const [],
    this.previewRows = const [],
    this.previewDocuments = const [],
    this.warnings = const [],
    this.failure,
  });

  final TransferFormat format;
  final FormatOptions options;
  final List<InferredColumn> columns;
  final List<ResultRow> previewRows;
  final List<String> previewDocuments;
  final List<String> warnings;
  final TransferFailure? failure;

  bool get hasColumns => columns.isNotEmpty;
}

sealed class ImportTarget {
  const ImportTarget();
}

class ExistingTableTarget extends ImportTarget {
  const ExistingTableTarget(this.table);

  final TableRef table;
}

@immutable
class NewTableColumn {
  const NewTableColumn({
    required this.name,
    required this.typeName,
    required this.kind,
    required this.nullable,
  });

  final String name;
  final String typeName;
  final ColumnKind kind;
  final bool nullable;
}

class NewTableTarget extends ImportTarget {
  const NewTableTarget(this.table, this.columns);

  final TableRef table;
  final List<NewTableColumn> columns;
}

class CollectionTarget extends ImportTarget {
  const CollectionTarget({required this.database, required this.collection});

  final String database;
  final String collection;
}

@immutable
class ColumnMapping {
  const ColumnMapping(this.sourceIndex, this.targetColumn);

  final int sourceIndex;
  final String targetColumn;
}

enum ImportErrorPolicy { stop, skip }

@immutable
class ImportPlan {
  const ImportPlan({
    required this.sessionId,
    required this.format,
    required this.options,
    this.target,
    this.mappings = const [],
    this.errorPolicy = ImportErrorPolicy.stop,
    this.maxRowErrors = 0,
    this.confirmed = false,
  });

  final String sessionId;
  final TransferFormat format;
  final FormatOptions options;
  final ImportTarget? target;
  final List<ColumnMapping> mappings;
  final ImportErrorPolicy errorPolicy;
  final int maxRowErrors;
  final bool confirmed;
}

@immutable
class ImportRowError {
  const ImportRowError({
    required this.line,
    required this.column,
    required this.message,
  });

  final int line;
  final String column;
  final String message;
}

@immutable
class ImportSummary {
  const ImportSummary({
    this.rowsCommitted = 0,
    this.rowsSkipped = 0,
    this.rowErrors = const [],
    this.ddl = '',
  });

  final int rowsCommitted;
  final int rowsSkipped;
  final List<ImportRowError> rowErrors;
  final String ddl;
}

sealed class ImportEvent {
  const ImportEvent();
}

class ImportProgressed extends ImportEvent {
  const ImportProgressed({
    required this.rowsCommitted,
    required this.bytesRead,
  });

  final int rowsCommitted;
  final int bytesRead;
}

class ImportFailed extends ImportEvent {
  const ImportFailed(this.failure);

  final TransferFailure failure;
}

class ImportFinished extends ImportEvent {
  const ImportFinished(this.summary);

  final ImportSummary summary;
}
