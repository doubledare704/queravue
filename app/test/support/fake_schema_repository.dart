import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/schema/data/schema_repository.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';

class FakeSchemaRepository implements SchemaRepository {
  @override
  Future<List<String>> listDatabases(
    String sessionId, {
    bool refresh = false,
  }) async => ['postgres'];

  @override
  Future<List<String>> listSchemas(
    String sessionId, {
    String? database,
    bool refresh = false,
  }) async => ['public'];

  @override
  Future<List<SchemaObject>> listObjects(
    String sessionId, {
    String? database,
    String? schema,
    bool refresh = false,
  }) async => const [
    SchemaObject(
      name: 'customers',
      type: SchemaObjectType.table,
      rowCountEstimate: 1250,
    ),
    SchemaObject(
      name: 'orders',
      type: SchemaObjectType.table,
      rowCountEstimate: 1000000,
    ),
  ];

  @override
  Future<TableDetails> getTableDetails(
    String sessionId,
    TableRef tableRef, {
    bool refresh = false,
  }) async => TableDetails(
    tableRef: tableRef,
    type: SchemaObjectType.table,
    canEdit: true,
    columns: const [
      ColumnDetails(
        name: 'id',
        typeName: 'int4',
        kind: ColumnKind.integer,
        nullable: false,
        isPrimaryKey: true,
      ),
      ColumnDetails(
        name: 'name',
        typeName: 'text',
        kind: ColumnKind.text,
        nullable: true,
        isPrimaryKey: false,
      ),
    ],
  );

  @override
  Future<void> refreshSchema(String sessionId, [TableRef? tableRef]) async {}
}
