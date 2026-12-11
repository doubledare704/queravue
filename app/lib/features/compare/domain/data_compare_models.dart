import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'compare_models.dart';

@immutable
class TableRefModel {
  const TableRefModel({
    this.database = '',
    this.schema = '',
    required this.table,
  });

  final String database;
  final String schema;
  final String table;

  String get displayName => schema.isEmpty ? table : '$schema.$table';

  @override
  bool operator ==(Object other) =>
      other is TableRefModel &&
      other.database == database &&
      other.schema == schema &&
      other.table == table;

  @override
  int get hashCode => Object.hash(database, schema, table);
}

@immutable
class TablePairConfig {
  const TablePairConfig({
    required this.source,
    required this.target,
    this.keyColumns = const [],
    this.columnMap = const {},
    this.ignoredColumns = const [],
    this.ignoredTargetColumns = const [],
    this.tolerances = const {},
  });

  final TableRefModel source;
  final TableRefModel target;
  final List<String> keyColumns;
  final Map<String, String> columnMap;
  final List<String> ignoredColumns;
  final List<String> ignoredTargetColumns;
  final Map<String, double> tolerances;

  TablePairConfig copyWith({
    TableRefModel? source,
    TableRefModel? target,
    List<String>? keyColumns,
    Map<String, String>? columnMap,
    List<String>? ignoredColumns,
    List<String>? ignoredTargetColumns,
    Map<String, double>? tolerances,
  }) => TablePairConfig(
    source: source ?? this.source,
    target: target ?? this.target,
    keyColumns: keyColumns ?? this.keyColumns,
    columnMap: columnMap ?? this.columnMap,
    ignoredColumns: ignoredColumns ?? this.ignoredColumns,
    ignoredTargetColumns: ignoredTargetColumns ?? this.ignoredTargetColumns,
    tolerances: tolerances ?? this.tolerances,
  );

  @override
  bool operator ==(Object other) =>
      other is TablePairConfig &&
      other.source == source &&
      other.target == target &&
      listEquals(other.keyColumns, keyColumns) &&
      mapEquals(other.columnMap, columnMap) &&
      listEquals(other.ignoredColumns, ignoredColumns) &&
      listEquals(other.ignoredTargetColumns, ignoredTargetColumns) &&
      mapEquals(other.tolerances, tolerances);

  @override
  int get hashCode => Object.hash(
    source,
    target,
    Object.hashAll(keyColumns),
    Object.hashAllUnordered(
      columnMap.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAll(ignoredColumns),
    Object.hashAll(ignoredTargetColumns),
    Object.hashAllUnordered(
      tolerances.entries.map((e) => Object.hash(e.key, e.value)),
    ),
  );
}

@immutable
class ProposedPairsResult {
  const ProposedPairsResult({this.pairs = const [], this.refused = const []});

  final List<TablePairConfig> pairs;
  final List<CompareFailure> refused;
}

@immutable
class DataDiffOptionsModel {
  const DataDiffOptionsModel({
    this.diskCapBytes = 0,
    this.throttleRowsPerSecond = 0,
  });

  final int diskCapBytes;
  final int throttleRowsPerSecond;
}

@immutable
class PairCountsModel {
  const PairCountsModel({
    required this.pair,
    this.onlySource = 0,
    this.onlyTarget = 0,
    this.changed = 0,
    this.same = 0,
    this.columnsCompared = 0,
    this.columnsTotal = 0,
    this.warnings = const [],
  });

  final int pair;
  final int onlySource;
  final int onlyTarget;
  final int changed;
  final int same;
  final int columnsCompared;
  final int columnsTotal;
  final List<String> warnings;

  int get totalDiff => onlySource + onlyTarget + changed;
}

sealed class DataDiffEvent {
  const DataDiffEvent();
}

final class DataDiffProgressEvent extends DataDiffEvent {
  const DataDiffProgressEvent(this.pair, this.sourceRows, this.targetRows);

  final int pair;
  final int sourceRows;
  final int targetRows;
}

final class DataDiffPairDoneEvent extends DataDiffEvent {
  const DataDiffPairDoneEvent(this.counts);

  final PairCountsModel counts;
}

final class DataDiffDoneEvent extends DataDiffEvent {
  const DataDiffDoneEvent(this.diffId, this.readAt);

  final String diffId;
  final DateTime readAt;
}

enum DiffRowKind { any, onlySource, onlyTarget, changed }

@immutable
class DiffRowKey {
  const DiffRowKey(this.values);

  final List<String> values;

  /// Length-prefixed canonical key for in-memory Set/Map identity only.
  String get canonical => [for (final v in values) '${v.length}:$v'].join('|');

  String get displayLabel => values.map(readableDocumentValue).join(', ');

  @override
  bool operator ==(Object other) =>
      other is DiffRowKey && listEquals(other.values, values);

  @override
  int get hashCode => Object.hashAll(values);
}

@immutable
class DiffRowRefModel {
  const DiffRowRefModel({required this.key, required this.kind});

  final DiffRowKey key;
  final DiffRowKind kind;
}

@immutable
class DiffRowsPage {
  const DiffRowsPage({required this.rows, this.nextPageToken = ''});

  final List<DiffRowRefModel> rows;
  final String nextPageToken;
}

@immutable
class RowSideData {
  const RowSideData({
    required this.present,
    this.columns = const [],
    this.values = const [],
    this.differingColumns = const {},
  });

  final bool present;
  final List<String> columns;
  final List<String> values;
  final Set<String> differingColumns;
}

@immutable
class RowPairData {
  const RowPairData({
    required this.key,
    required this.source,
    required this.target,
  });

  final DiffRowKey key;
  final RowSideData source;
  final RowSideData target;
}

enum SyncDirection { sourceToTarget, targetToSource }

enum SyncSelectionMode { all, byKind, checkedRows }

@immutable
class SyncSelectionSpec {
  const SyncSelectionSpec({
    required this.pair,
    this.kinds = const {},
    this.keys = const [],
  });

  final int pair;
  final Set<DiffRowKind> kinds;
  final List<DiffRowKey> keys;
}

@immutable
class SyncScriptPreview {
  const SyncScriptPreview({
    required this.script,
    required this.readAt,
    required this.counts,
  });

  final String script;
  final DateTime readAt;
  final PairCountsModel counts;

  String get readAtLabel {
    final dt = readAt.isUtc ? readAt : readAt.toLocal();
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}

@immutable
class ApplySyncOutcome {
  const ApplySyncOutcome({
    this.inserted = 0,
    this.updated = 0,
    this.deleted = 0,
    this.conflicts = 0,
    this.conflictKeys = const [],
  });

  final int inserted;
  final int updated;
  final int deleted;
  final int conflicts;
  final List<DiffRowKey> conflictKeys;
}

sealed class ApplySyncEvent {
  const ApplySyncEvent();
}

final class ApplySyncProgressEvent extends ApplySyncEvent {
  const ApplySyncProgressEvent(this.committed, this.total);

  final int committed;
  final int total;
}

final class ApplySyncDoneEvent extends ApplySyncEvent {
  const ApplySyncDoneEvent(this.result);

  final ApplySyncOutcome result;
}

const _extendedJsonNumbers = {
  r'$numberInt',
  r'$numberLong',
  r'$numberDouble',
  r'$numberDecimal',
};

String readableDocumentValue(String text) {
  if (!text.startsWith('{"\$')) return text;
  try {
    final decoded = jsonDecode(text);
    if (decoded is! Map || decoded.length != 1) return text;
    final tag = decoded.keys.single as String;
    final inner = decoded[tag];
    if (_extendedJsonNumbers.contains(tag)) return '$inner';
    if (tag == r'$oid') return 'ObjectId("$inner")';
  } on FormatException {
    return text;
  }
  return text;
}
