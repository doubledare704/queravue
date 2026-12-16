import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/application/editor_tabs.dart';
import '../application/assistant_flow.dart';
import '../application/assistant_panel_controller.dart';
import '../data/assistant_repository.dart';
import '../domain/assistant_models.dart';
import 'context_preview_dialog.dart';

void _tell(BuildContext context, String message) =>
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));

/// Opens the panel and sends the request. The first send to a non-local
/// provider shows what will be sent and waits for a yes (D5).
Future<void> runAssistantTask(
  BuildContext context,
  WidgetRef ref,
  EditorTab tab,
  AssistantTaskKind task, {
  String prompt = '',
}) async {
  ref.read(assistantPanelProvider(tab.id).notifier).open();
  final prepared = await prepareAsk(ref, tab, task, prompt: prompt);
  final ready = prepared.ready;
  if (ready == null) {
    if (context.mounted) _tell(context, prepared.problem ?? 'Cannot ask.');
    return;
  }
  final provider = ready.provider;
  if (!provider.local &&
      !ref
          .read(confirmedProvidersProvider)
          .contains(confirmationKey(provider))) {
    if (!context.mounted) return;
    final send = await showContextPreview(
      context,
      ref.read(assistantRepositoryProvider),
      ready.ask,
      confirm: true,
    );
    if (!send) return;
    ref.read(confirmedProvidersProvider.notifier).confirm(provider);
  }
  startAssistant(ref, tab, ready);
}

Future<void> showWhatWillBeSent(
  BuildContext context,
  WidgetRef ref,
  EditorTab tab, {
  AssistantTaskKind task = AssistantTaskKind.generateQuery,
  String prompt = '',
}) async {
  final prepared = await prepareAsk(ref, tab, task, prompt: prompt);
  final ready = prepared.ready;
  if (ready == null) {
    if (context.mounted) _tell(context, prepared.problem ?? 'Cannot preview.');
    return;
  }
  if (!context.mounted) return;
  await showContextPreview(
    context,
    ref.read(assistantRepositoryProvider),
    ready.ask,
    confirm: false,
  );
}
