import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/gen/queravue/v1/explain.pb.dart' show Plan;
import '../../editor/application/editor_tabs.dart';
import '../../editor/application/query_run.dart';
import '../../explain/application/plan_controller.dart';
import '../domain/assistant_models.dart';

/// What the assistant reads from a tab and how an accepted reply lands in it.
/// Applying only edits text; nothing here runs a statement (D6).
class AssistantSource {
  const AssistantSource({
    required this.connectionId,
    required this.queryText,
    required this.sessionId,
    required this.apply,
    this.errorText = '',
    this.plan,
  });

  final String connectionId;
  final String queryText;
  final String errorText;
  final Plan? plan;
  final Future<String?> Function() sessionId;
  final void Function(String sql) apply;

  bool get hasError => errorText.isNotEmpty;
  bool get hasPlan => plan != null;
}

AssistantSource? assistantSourceFor(
  WidgetRef ref,
  EditorTab tab, {
  AssistantTaskKind task = AssistantTaskKind.generateQuery,
}) {
  if (tab.isQuery) {
    final run = ref.read(queryRunProvider(tab.id));
    final sessionId = ref
        .read(queryRunProvider(tab.id).notifier)
        .ensureSessionId;
    void openInNewTab(String sql) =>
        ref.read(editorTabsProvider.notifier).open(tab.connectionId)
          ..controller.text = sql;
    final failed = run.phase == RunPhase.failed;
    if (task == AssistantTaskKind.fixError && failed) {
      final snapshot = run.sentText;
      final index = run.failedStatement;
      final statement = index == null ? null : run.statementTextOf(index);
      final range = index != null && index < run.plan.length
          ? run.plan[index]
          : null;
      final scoped = statement != null && statement.isNotEmpty && range != null;
      return AssistantSource(
        connectionId: tab.connectionId,
        queryText: scoped ? statement : snapshot,
        errorText: run.message ?? '',
        sessionId: sessionId,
        apply: (sql) {
          if (tab.controller.text != snapshot) {
            openInNewTab(sql);
            return;
          }
          if (!scoped) {
            tab.controller.text = sql;
            return;
          }
          final raw = snapshot.substring(range.start, range.end);
          final start = range.start + raw.length - raw.trimLeft().length;
          tab.controller.text = snapshot.replaceRange(
            start,
            start + statement.length,
            sql,
          );
        },
      );
    }
    return AssistantSource(
      connectionId: tab.connectionId,
      queryText: tab.controller.text,
      errorText: failed ? run.message ?? '' : '',
      sessionId: sessionId,
      apply: (sql) => tab.controller.text = sql,
    );
  }
  if (tab.isPlan) {
    final plan = ref.read(planControllerProvider(tab.id));
    final controller = ref.read(planControllerProvider(tab.id).notifier);
    return AssistantSource(
      connectionId: tab.connectionId,
      queryText: controller.statement,
      plan: plan.plan?.plan,
      sessionId: () async => controller.sessionId,
      apply: (sql) =>
          ref
                  .read(editorTabsProvider.notifier)
                  .open(tab.connectionId)
                  .controller
                  .text =
              sql,
    );
  }
  return null;
}

AssistantProviderConfig? firstUsableProvider(
  List<AssistantProviderConfig> providers,
  String? preferredId,
) {
  final usable = providers.where(isUsableProvider).toList();
  return usable.where((p) => p.id == preferredId).firstOrNull ??
      usable.firstOrNull;
}

bool isUsableProvider(AssistantProviderConfig p) =>
    p.model.isNotEmpty && (p.hasApiKey || !p.kind.needsKey);
