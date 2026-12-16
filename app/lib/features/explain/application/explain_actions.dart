import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../../../shared/actions/app_action.dart';
import '../../../shared/actions/key_chord.dart';
import '../../completion/domain/statement_window.dart';
import '../../connections/application/connection_session.dart';
import '../../connections/application/connections_controller.dart';
import '../../documents/application/document_tab_controller.dart';
import '../../documents/pipeline_builder/application/pipeline_builder_controller.dart';
import '../../editor/application/editor_tabs.dart';
import '../../editor/domain/text_offsets.dart';
import '../../history/domain/history_models.dart';
import '../../mongo_sql/application/mongo_sql_controller.dart';
import '../../mongo_sql/domain/mongo_sql_translation.dart';
import '../../query_builder/application/sql_query_builder_controller.dart';
import '../domain/mongo_explain_target.dart';
import '../presentation/plan_compare_flows.dart';
import '../presentation/plan_file_flows.dart';
import 'plan_controller.dart';

final connectionCanExplainProvider = Provider.family<bool, String>(
  (ref, id) =>
      ref.watch(connectionCapabilitiesProvider(id))?.contains('explain') ??
      false,
);

const explainChord = KeyChord(LogicalKeyboardKey.f7);
const explainAnalyzeChord = KeyChord(LogicalKeyboardKey.f7, shift: true);
const openPlanChord = KeyChord(LogicalKeyboardKey.f7, primary: true);

bool openExplain(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
  ExplainTarget Function() target, {
  ExplainMode mode = explainEstimate,
}) {
  if (!ref.read(connectionCanExplainProvider(connectionId))) return false;
  final ExplainTarget request;
  try {
    request = target();
  } on FormatException catch (error) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(error.message.toString())));
    return false;
  }
  final tabs = ref.read(editorTabsProvider.notifier);
  final tab = tabs.restoreTab(
    connectionId: connectionId,
    kind: TabKind.plan,
    title: 'Query plan',
  );
  ref.read(selectedConnectionProvider.notifier).select(connectionId);
  tabs.select(tab.id);
  unawaited(
    ref.read(planControllerProvider(tab.id).notifier).load((
      connectionId: connectionId,
      target: request,
    ), mode),
  );
  return true;
}

ExplainTarget _sql(String text) {
  if (text.trim().isEmpty) {
    throw const FormatException('Choose a statement to explain.');
  }
  return ExplainTarget(sql: SqlExplainTarget(text: text.trim()));
}

String _statement(EditorTab tab) {
  final editor = tab.controller;
  final selection = editor.selection;
  if (!selection.isCollapsed) return editor.selectedText;
  final lines = [
    for (var i = 0; i < editor.codeLines.length; i++) editor.codeLines[i].text,
  ];
  final cursor = offsetOfPosition(
    lines,
    selection.extentIndex,
    selection.extentOffset,
  );
  return tab.isShell
      ? shellStatementWindow(editor.text, cursor).text
      : sqlStatementWindow(editor.text, cursor, bounded: false).text;
}

String _defaultDatabase(WidgetRef ref, String id) =>
    ref
        .read(connectionsControllerProvider)
        .value
        ?.where((profile) => profile.id == id)
        .firstOrNull
        ?.params['database'] ??
    '';

void explainEditorTab(
  BuildContext context,
  WidgetRef ref,
  EditorTab tab, {
  ExplainMode mode = explainEstimate,
}) => openExplain(context, ref, tab.connectionId, () {
  if (tab.isCollection) {
    final state = ref.read(documentTabProvider(tab.id));
    return mongoFindTarget(state.database, state.collection, state.draft);
  }
  if (tab.isShell) {
    final database = tab.shellDatabase.isEmpty
        ? _defaultDatabase(ref, tab.connectionId)
        : tab.shellDatabase;
    return shellExplainTarget(_statement(tab), database);
  }
  if (tab.isMongoSql) {
    return switch (ref.read(mongoSqlControllerProvider(tab)).current) {
      MongoSqlFind(:final database, :final collection, :final query) =>
        mongoFindTarget(database, collection, query),
      MongoSqlAggregate(
        :final database,
        :final collection,
        :final pipelineEjson,
      ) =>
        mongoTarget(
          database,
          collection,
          'aggregate',
          '{"pipeline":$pipelineEjson}',
        ),
      null => throw const FormatException(
        'Generate MQL before opening a plan.',
      ),
    };
  }
  final builder = ref.read(sqlQueryBuilderProvider(tab.id));
  return _sql(builder.inBuilderMode ? builder.generatedSql : _statement(tab));
}, mode: mode);

bool explainPipeline(
  BuildContext context,
  WidgetRef ref,
  PipelineTarget target,
  ExplainMode mode,
) => openExplain(context, ref, target.connectionId, () {
  final stages = ref.read(pipelineBuilderProvider(target)).stages;
  return mongoPipelineExplainTarget(target.database, target.collection, stages);
}, mode: mode);

String? historyExplainConnection(HistoryItem item, String? activeId) =>
    item.connectionId.isEmpty ? activeId : item.connectionId;

bool explainHistoryItem(
  BuildContext context,
  WidgetRef ref,
  HistoryItem item,
  ExplainMode mode,
) {
  final id = historyExplainConnection(
    item,
    ref.read(selectedConnectionProvider),
  );
  if (id == null) return false;
  return openExplain(context, ref, id, () {
    final capabilities = ref.read(connectionCapabilitiesProvider(id));
    if (capabilities?.contains('execute') ?? false) return _sql(item.queryText);
    return mongoHistoryExplainTarget(item.queryText, _defaultDatabase(ref, id));
  }, mode: mode);
}

EditorTab? _active(ActionWatch watch) =>
    watch(editorTabsProvider).activeFor(watch(selectedConnectionProvider));

bool _canExplainActive(ActionWatch watch) {
  final tab = _active(watch);
  if (tab == null || !watch(connectionCanExplainProvider(tab.connectionId))) {
    return false;
  }
  if (tab.isMongoSql) {
    return watch(mongoSqlControllerProvider(tab)).current != null;
  }
  return tab.isQuery || tab.isShell || tab.isCollection;
}

String explainActionId(ExplainMode mode) =>
    mode == explainEstimate ? 'explain.estimate' : 'explain.analyze';

List<AppAction> explainActions() => [
  for (final (mode, title, chord) in [
    (explainEstimate, 'Explain', explainChord),
    (explainAnalyze, 'Explain analyze', explainAnalyzeChord),
  ])
    AppAction(
      id: explainActionId(mode),
      title: title,
      subtitle: 'Current SQL statement, document find, or generated MQL',
      category: ActionCategory.editor,
      defaultChord: chord,
      hideWhenDisabled: true,
      enabledWhen: _canExplainActive,
      run: (context, ref) async {
        final tab = _active(ref.read);
        if (tab != null) explainEditorTab(context, ref, tab, mode: mode);
      },
    ),
];

EditorTab? activePlanTab(ActionWatch watch) {
  final tab = _active(watch);
  return tab != null && tab.isPlan ? tab : null;
}

bool canSaveActivePlan(ActionWatch watch) {
  final tab = activePlanTab(watch);
  if (tab == null) return false;
  final state = watch(planControllerProvider(tab.id));
  return state.plan != null && !state.busy;
}

List<AppAction> planFileActions() => [
  AppAction(
    id: 'explain.savePlan',
    title: 'Save plan…',
    subtitle: 'Write the plan to a .plan.json workspace file',
    category: ActionCategory.workspace,
    hideWhenDisabled: true,
    enabledWhen: canSaveActivePlan,
    run: (context, ref) async {
      final tab = activePlanTab(ref.read);
      if (tab != null) await savePlanFlow(context, ref, tab.id);
    },
  ),
  AppAction(
    id: 'explain.openPlan',
    title: 'Open plan…',
    subtitle: 'Show a saved .plan.json file read-only',
    category: ActionCategory.workspace,
    defaultChord: openPlanChord,
    run: openPlanFlow,
  ),
  AppAction(
    id: 'explain.comparePlans',
    title: 'Compare plans…',
    subtitle: 'Pick two saved .plan.json files and show them side by side',
    category: ActionCategory.workspace,
    run: comparePlansFlow,
  ),
  AppAction(
    id: 'explain.compareWithPlan',
    title: 'Compare with another plan…',
    subtitle: 'Compare the open plan with a saved .plan.json file',
    category: ActionCategory.workspace,
    hideWhenDisabled: true,
    enabledWhen: canSaveActivePlan,
    run: (context, ref) async {
      final tab = activePlanTab(ref.read);
      if (tab != null) await comparePlanWithAnotherFlow(context, ref, tab.id);
    },
  ),
];
