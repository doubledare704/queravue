import 'package:flutter/foundation.dart';

enum ChangeRisk { safe, destructive, lossy, unsupported }

enum CompareErrorKind {
  unspecified,
  invalid,
  unsupported,
  keyMissing,
  typesNotComparable,
  unmappedColumns,
  tooLarge,
  confirmationRequired,
  conflict,
  preflightFailed,
}

class CompareFailure implements Exception {
  const CompareFailure(this.kind, this.message, {this.hint = ''});

  final CompareErrorKind kind;
  final String message;
  final String hint;

  @override
  String toString() => hint.isEmpty ? message : '$message. $hint';
}

@immutable
class CompareSideRef {
  const CompareSideRef({
    required this.connectionId,
    this.database = '',
    this.schema = '',
  });

  final String connectionId;
  final String database;
  final String schema;

  CompareSideRef copyWith({
    String? connectionId,
    String? database,
    String? schema,
  }) => CompareSideRef(
    connectionId: connectionId ?? this.connectionId,
    database: database ?? this.database,
    schema: schema ?? this.schema,
  );

  @override
  bool operator ==(Object other) =>
      other is CompareSideRef &&
      other.connectionId == connectionId &&
      other.database == database &&
      other.schema == schema;

  @override
  int get hashCode => Object.hash(connectionId, database, schema);
}

@immutable
class SchemaChangeRow {
  const SchemaChangeRow({
    required this.id,
    required this.table,
    required this.summary,
    required this.risk,
    this.reason = '',
    this.breaksViews = const [],
    this.dependsOn = const [],
    this.possibleRenameWith = '',
    this.column = '',
    this.dropsColumn = false,
  });

  final String id;
  final String table;
  final String summary;
  final ChangeRisk risk;
  final String reason;
  final List<String> breaksViews;
  final List<String> dependsOn;
  final String possibleRenameWith;
  final String column;
  final bool dropsColumn;

  bool get breaksAnyView => breaksViews.isNotEmpty;
  bool get isPossibleRename => possibleRenameWith.isNotEmpty;
  bool get isSelectable => risk != ChangeRisk.unsupported;
}

@immutable
class SchemaDiffSummary {
  const SchemaDiffSummary({
    required this.diffId,
    required this.changeCount,
    this.notMigrated = const [],
    this.unsupportedObjects = const {},
  });

  final String diffId;
  final int changeCount;
  final List<String> notMigrated;
  final Map<String, int> unsupportedObjects;
}

sealed class SchemaDiffEvent {
  const SchemaDiffEvent();
}

final class SchemaDiffProgress extends SchemaDiffEvent {
  const SchemaDiffProgress(this.step, this.done, this.total);

  final String step;
  final int done;
  final int total;
}

final class SchemaDiffFinished extends SchemaDiffEvent {
  const SchemaDiffFinished(this.summary);

  final SchemaDiffSummary summary;
}

@immutable
class MigrationStatement {
  const MigrationStatement({
    required this.sql,
    required this.summary,
    this.destructive = false,
  });

  final String sql;
  final String summary;
  final bool destructive;
}

@immutable
class MigrationPreview {
  const MigrationPreview({
    required this.statements,
    this.warnings = const [],
    this.addedChangeIds = const [],
    this.transactional = false,
  });

  final List<MigrationStatement> statements;
  final List<String> warnings;
  final List<String> addedChangeIds;
  final bool transactional;

  int get destructiveCount => statements.where((s) => s.destructive).length;

  String get script => statements.map((s) => s.sql).join('\n');
}

@immutable
class MigrationOutcome {
  const MigrationOutcome({
    required this.executed,
    required this.total,
    this.error,
  });

  final int executed;
  final int total;
  final String? error;

  bool get complete => executed == total && error == null;
}
