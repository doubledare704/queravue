import '../../compare/domain/compare_models.dart';
import '../../compare/domain/data_compare_models.dart';
import '../../editor/application/editor_tabs.dart';
import '../../transfer/domain/transfer_models.dart';
import '../../workspace/domain/workspace_models.dart';
import '../domain/job_draft.dart';
import '../domain/task_models.dart';

JobDraft scriptDraftFromText({
  required String connectionId,
  required String name,
  required String text,
}) => JobDraft(
  connectionId: connectionId,
  name: name,
  kind: JobKind.script,
  script: ScriptDraft(inlineText: text),
);

JobDraft scriptDraftFromFile({
  required String connectionId,
  required FilePath file,
}) => JobDraft(
  connectionId: connectionId,
  name: file.name,
  kind: JobKind.script,
  script: ScriptDraft(rootId: file.root, path: file.path, fromFile: true),
);

JobDraft scriptDraftFromTab(EditorTab tab, {FilePath? boundFile}) {
  final selected = tab.controller.selectedText;
  if (boundFile != null && selected.trim().isEmpty) {
    return scriptDraftFromFile(connectionId: tab.connectionId, file: boundFile);
  }
  return scriptDraftFromText(
    connectionId: tab.connectionId,
    name: tab.title,
    text: selected.trim().isNotEmpty ? selected : tab.controller.text,
  );
}

JobDraft? exportDraftFromSource(ExportSource source, ExportSettings settings) {
  final ExportSourceDraft draft;
  final String connectionId;
  switch (source) {
    case TableExportSource():
      connectionId = source.connectionId;
      draft = TableSourceDraft(
        table: source.table,
        columns: source.columns,
        filter: source.filter,
        sort: source.sort,
      );
    case CollectionExportSource():
      connectionId = source.connectionId;
      draft = CollectionSourceDraft(
        database: source.database,
        collection: source.collection,
        filterEjson: source.filterEjson,
        projectionEjson: source.projectionEjson,
        sortEjson: source.sortEjson,
        fieldPaths: settings.fieldPaths,
      );
    case ResultExportSource():
      return null;
  }
  if (connectionId.isEmpty) return null;
  return JobDraft(
    connectionId: connectionId,
    name: 'Export ${source.title}',
    kind: JobKind.export,
    export: ExportDraft(
      source: draft,
      format: settings.format,
      options: settings.options,
    ),
  );
}

JobDraft importDraftFromPlan({
  required String connectionId,
  required String fileName,
  required ImportPlan plan,
}) => JobDraft(
  connectionId: connectionId,
  name: 'Import $fileName',
  kind: JobKind.import,
  import: ImportDraft(
    path: fileName,
    format: plan.format,
    options: plan.options,
    target: plan.target,
    mappings: plan.mappings,
    errorPolicy: plan.errorPolicy,
    maxRowErrors: plan.maxRowErrors,
  ),
);

bool canScheduleSource(ExportSource source) => switch (source) {
  TableExportSource(:final connectionId) => connectionId.isNotEmpty,
  CollectionExportSource(:final connectionId) => connectionId.isNotEmpty,
  ResultExportSource() => false,
};

JobDraft compareDraftFromSides({
  required String name,
  required CompareSideRef source,
  required CompareSideRef target,
  required bool schema,
  required bool data,
  List<TablePairConfig> pairs = const [],
}) => JobDraft(
  connectionId: source.connectionId,
  name: name,
  kind: JobKind.compare,
  compare: CompareDraft(
    targetConnectionId: target.connectionId,
    sourceDatabase: source.database,
    targetDatabase: target.database,
    schema: schema,
    data: data,
    pairs: pairs,
  ),
);
