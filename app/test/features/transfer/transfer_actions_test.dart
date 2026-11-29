import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/features/transfer/application/transfer_actions.dart';
import 'package:queravue/features/transfer/application/transfer_capabilities.dart';
import 'package:queravue/features/transfer/presentation/transfer_flows.dart';

EditorTab _tab(TabKind kind) => EditorTab(
  id: 't',
  connectionId: 'c',
  title: 'people',
  kind: kind,
  tableRef: const TableRef(table: 'people'),
);

void main() {
  const sql = TransferCapabilities({'execute', 'bulk_load'});
  const documents = TransferCapabilities({'document_store', 'document_load'});
  const readOnlySql = TransferCapabilities({'execute'});
  const nothing = TransferCapabilities({});

  test('export is offered for results, tables and collections', () {
    expect(canExportTab(_tab(TabKind.query), sql), isTrue);
    expect(canExportTab(_tab(TabKind.table), sql), isTrue);
    expect(canExportTab(_tab(TabKind.collection), documents), isTrue);
    expect(canExportTab(_tab(TabKind.collection), sql), isFalse);
    expect(canExportTab(_tab(TabKind.table), nothing), isFalse);
    expect(canExportTab(_tab(TabKind.designer), sql), isFalse);
  });

  test('import needs bulk or document loading on the tab it targets', () {
    expect(canImportTab(_tab(TabKind.table), sql), isTrue);
    expect(canImportTab(_tab(TabKind.collection), documents), isTrue);
    expect(canImportTab(_tab(TabKind.collection), sql), isFalse);
    expect(canImportTab(_tab(TabKind.query), sql), isFalse);
    expect(canImportTab(_tab(TabKind.table), nothing), isFalse);
  });

  test('capabilities gate the table, document and SQL paths', () {
    expect(sql.canCreateTables, isTrue);
    expect(readOnlySql.canImport, isFalse);
    expect(documents.canImport, isTrue);
    expect(documents.runsSql, isFalse);
    expect(nothing.canExport, isFalse);
  });

  test('the palette entries have shortcuts', () {
    final actions = transferActions();
    expect(actions.map((a) => a.id), ['transfer.export', 'transfer.import']);
    expect(actions.every((a) => a.defaultChord != null), isTrue);
  });
}
