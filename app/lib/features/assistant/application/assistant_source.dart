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

AssistantSource? assistantSourceFor(WidgetRef ref, EditorTab tab) {
  if (tab.isQuery) {
    final run = ref.read(queryRunProvider(tab.id));
    return AssistantSource(
      connectionId: tab.connectionId,
      queryText: tab.controller.text,
      errorText: run.phase == RunPhase.failed ? run.message ?? '' : '',
      sessionId: ref.read(queryRunProvider(tab.id).notifier).ensureSessionId,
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
      apply: (sql) {
        final opened = ref
            .read(editorTabsProvider.notifier)
            .open(tab.connectionId);
        opened.controller.text = sql;
      },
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
