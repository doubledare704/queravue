import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connection_session.dart';
import '../../connections/application/connections_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../../editor/application/query_run.dart';
import '../../schema/domain/schema_models.dart';
import '../../table_view/domain/table_models.dart';
import '../application/import_state.dart';
import '../application/transfer_capabilities.dart';
import '../domain/transfer_models.dart';
import 'export_dialog.dart';
import 'import_wizard.dart';

EditorTab? _activeTab(WidgetRef ref) => ref
    .read(editorTabsProvider)
    .activeFor(ref.read(selectedConnectionProvider));

bool canExportTab(EditorTab tab, TransferCapabilities capabilities) =>
    switch (tab.kind) {
      TabKind.query || TabKind.table => capabilities.runsSql,
      TabKind.collection => capabilities.readsDocuments,
      _ => false,
    };

bool canImportTab(EditorTab tab, TransferCapabilities capabilities) =>
    switch (tab.kind) {
      TabKind.table => capabilities.loadsTables || capabilities.runsSql,
      TabKind.collection => capabilities.loadsDocuments,
      _ => false,
    };

Future<void> exportActiveTabFlow(BuildContext context, WidgetRef ref) async {
  final tab = _activeTab(ref);
  if (tab == null) return;
  final table = tab.tableRef;
  switch (tab.kind) {
    case TabKind.query:
      return exportResultFlow(context, ref, tab);
    case TabKind.table when table != null:
      return exportTableFlow(context, ref, tab.connectionId, table);
    case TabKind.collection when table != null:
      return exportCollectionFlow(context, ref, tab.connectionId, table);
    default:
      return;
  }
}

Future<void> exportResultFlow(
  BuildContext context,
  WidgetRef ref,
  EditorTab tab,
) async {
  final result = ref.read(queryRunProvider(tab.id)).active;
  final resultId = result?.resultId;
  if (resultId == null || !result!.hasRows) {
    _say(context, 'Run a statement that returns rows first.');
    return;
  }
  await showExportDialog(
    context,
    ResultExportSource(title: tab.title, resultId: resultId),
  );
}

Future<void> exportTableFlow(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
  TableRef table, {
  TableFilter filter = const TableFilter(),
  List<SortClause> sort = const [],
}) async {
  final session = await ref
      .read(connectionSessionProvider(connectionId).notifier)
      .connect();
  if (session == null || !context.mounted) return;
  await showExportDialog(
    context,
    TableExportSource(
      title: table.table,
      sessionId: session.id,
      connectionId: connectionId,
      table: table,
      filter: filter,
      sort: sort,
    ),
  );
}

Future<void> exportCollectionFlow(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
  TableRef collection,
) async {
  final session = await ref
      .read(connectionSessionProvider(connectionId).notifier)
      .connect();
  if (session == null || !context.mounted) return;
  await showExportDialog(
    context,
    CollectionExportSource(
      title: collection.table,
      sessionId: session.id,
      connectionId: connectionId,
      database: collection.database,
      collection: collection.table,
    ),
  );
}

Future<void> importActiveTabFlow(BuildContext context, WidgetRef ref) async {
  final tab = _activeTab(ref);
  final table = tab?.tableRef;
  if (tab == null || table == null) return;
  switch (tab.kind) {
    case TabKind.table:
      return importFlow(context, ref, tab.connectionId, TableOrigin(table));
    case TabKind.collection:
      return importFlow(
        context,
        ref,
        tab.connectionId,
        CollectionOrigin(database: table.database, collection: table.table),
      );
    default:
      return;
  }
}

Future<void> importFlow(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
  ImportOrigin origin,
) async {
  final session = await ref
      .read(connectionSessionProvider(connectionId).notifier)
      .connect();
  if (session == null || !context.mounted) return;
  final production =
      ref
          .read(connectionsControllerProvider)
          .value
          ?.where((profile) => profile.id == connectionId)
          .firstOrNull
          ?.production ??
      false;
  await showImportWizard(
    context,
    ImportContext(
      connectionId: connectionId,
      sessionId: session.id,
      origin: origin,
      capabilities: TransferCapabilities(session.capabilities),
      production: production,
    ),
  );
}

void _say(BuildContext context, String message) =>
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
