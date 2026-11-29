import '../../../core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/mockdata.pbenum.dart';
import '../../../core_client/gen/queravue/v1/schema.pb.dart' as schema_pb;
import '../../../core_client/gen/queravue/v1/transfer.pb.dart' as transfer_pb;
import '../../schema/domain/schema_models.dart';

export '../../../core_client/gen/queravue/v1/mockdata.pbenum.dart'
    show MockErrorKind;

String targetKey(pb.MockTargetRef ref) => ref.hasCollection()
    ? 'c:${ref.collection.database}.${ref.collection.collection}'
    : 't:${ref.table.database}.${ref.table.schema}.${ref.table.table}';

String targetName(pb.MockTargetRef ref) =>
    ref.hasCollection() ? ref.collection.collection : ref.table.table;

String targetLabel(pb.MockTargetRef ref) {
  if (ref.hasCollection()) return ref.collection.collection;
  final schema = ref.table.schema;
  return schema.isEmpty || schema == 'main'
      ? ref.table.table
      : '$schema.${ref.table.table}';
}

bool isCollectionTarget(pb.MockTargetRef ref) => ref.hasCollection();

pb.MockTargetRef tableTarget(TableRef ref) => pb.MockTargetRef(
  table: schema_pb.TableRef(
    database: ref.database,
    schema: ref.schema,
    table: ref.table,
  ),
);

pb.MockTargetRef collectionTarget(TableRef ref) => pb.MockTargetRef(
  collection: transfer_pb.CollectionRef(
    database: ref.database,
    collection: ref.table,
  ),
);

String tableRefKey(schema_pb.TableRef ref) =>
    't:${ref.database}.${ref.schema}.${ref.table}';

String tableRefLabel(schema_pb.TableRef ref) =>
    ref.schema.isEmpty || ref.schema == 'main'
    ? ref.table
    : '${ref.schema}.${ref.table}';

class MockFailure implements Exception {
  const MockFailure(this.kind, this.message, {this.target, this.column = ''});

  factory MockFailure.fromProto(pb.MockError error) => MockFailure(
    error.kind,
    error.message,
    target: error.hasTarget() ? error.target : null,
    column: error.column,
  );

  final MockErrorKind kind;
  final String message;
  final pb.MockTargetRef? target;
  final String column;

  bool get needsConfirmation =>
      kind == MockErrorKind.MOCK_ERROR_KIND_CONFIRMATION_REQUIRED;
  bool get isCanceled => kind == MockErrorKind.MOCK_ERROR_KIND_CANCELED;

  @override
  String toString() => message;
}

class MockSuggestion {
  const MockSuggestion({
    required this.spec,
    required this.cycles,
    required this.fakerKinds,
    required this.warnings,
  });

  final pb.MockSpec spec;
  final List<pb.MockCycle> cycles;
  final List<String> fakerKinds;
  final List<String> warnings;
}

class MockPreviewTable {
  const MockPreviewTable({
    required this.target,
    required this.columns,
    required this.rows,
    required this.documents,
  });

  final pb.MockTargetRef target;
  final List<String> columns;
  final List<List<Object?>> rows;
  final List<String> documents;
}

sealed class MockRunEvent {
  const MockRunEvent();
}

final class MockProgressEvent extends MockRunEvent {
  const MockProgressEvent(this.target, this.rows, this.rowsPerSecond);

  final pb.MockTargetRef target;
  final int rows;
  final double rowsPerSecond;
}

final class MockTargetDoneEvent extends MockRunEvent {
  const MockTargetDoneEvent(this.target, this.rows, this.elapsedMs);

  final pb.MockTargetRef target;
  final int rows;
  final int elapsedMs;
}

final class MockSummaryEvent extends MockRunEvent {
  const MockSummaryEvent(this.rows, this.elapsedMs, this.done);

  final int rows;
  final int elapsedMs;
  final List<MockTargetDoneEvent> done;
}

final class MockErrorEvent extends MockRunEvent {
  const MockErrorEvent(this.failure);

  final MockFailure failure;
}
