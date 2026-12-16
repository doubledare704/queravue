import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../editor/application/editor_tabs.dart';
import '../domain/assistant_models.dart';
import 'assistant_availability.dart';
import 'assistant_panel_controller.dart';
import 'assistant_providers_controller.dart';
import 'assistant_source.dart';

class AssistantPreparation {
  const AssistantPreparation(this.ask, this.source, this.provider);

  final AssistantAsk ask;
  final AssistantSource source;
  final AssistantProviderConfig provider;
}

/// Why a request cannot be prepared, or the request itself.
typedef PreparedAsk = ({AssistantPreparation? ready, String? problem});

final confirmedProvidersProvider =
    NotifierProvider<ConfirmedProviders, Set<String>>(ConfirmedProviders.new);

String confirmationKey(AssistantProviderConfig p) =>
    '${p.id}|${p.kind.name}|${p.baseUrl}';

/// Provider endpoints whose outgoing context the user has seen this run (D5).
class ConfirmedProviders extends Notifier<Set<String>> {
  @override
  Set<String> build() => {};

  void confirm(AssistantProviderConfig p) =>
      state = {...state, confirmationKey(p)};
}

Future<PreparedAsk> prepareAsk(
  WidgetRef ref,
  EditorTab tab,
  AssistantTaskKind task, {
  String prompt = '',
}) async {
  if (!ref.read(assistantAvailableProvider)) {
    return (ready: null, problem: 'The assistant is not available.');
  }
  if (ref.read(assistantBlockReasonProvider(tab.connectionId))
      case final reason?) {
    return (ready: null, problem: reason);
  }
  final source = assistantSourceFor(ref, tab, task: task);
  if (source == null) return (ready: null, problem: 'Open a query tab first.');
  final List<AssistantProviderConfig> providers;
  try {
    providers = await ref.read(assistantProvidersProvider.future);
  } catch (e) {
    ref.invalidate(assistantProvidersProvider);
    return (ready: null, problem: 'Could not load the providers: $e');
  }
  final provider = firstUsableProvider(
    providers,
    ref.read(assistantPanelProvider(tab.id)).providerId,
  );
  if (provider == null) {
    return (
      ready: null,
      problem: 'Add a provider with a model in the assistant settings.',
    );
  }
  if (task == AssistantTaskKind.fixError && !source.hasError) {
    return (ready: null, problem: 'There is no failed query to fix.');
  }
  final sessionId = await source.sessionId();
  if (sessionId == null) {
    return (ready: null, problem: 'Could not open a session for this tab.');
  }
  if (ref.read(assistantBlockReasonProvider(tab.connectionId))
      case final reason?) {
    return (ready: null, problem: reason);
  }
  final ask = AssistantAsk(
    providerId: provider.id,
    task: task,
    sessionId: sessionId,
    prompt: prompt,
    queryText: source.queryText,
    errorText: source.errorText,
    plan:
        task == AssistantTaskKind.explain || task == AssistantTaskKind.optimize
        ? source.plan
        : null,
  );
  return (ready: AssistantPreparation(ask, source, provider), problem: null);
}

void startAssistant(WidgetRef ref, EditorTab tab, AssistantPreparation p) =>
    unawaited(ref.read(assistantPanelProvider(tab.id).notifier).start(p.ask));
