import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/assistant_repository.dart';
import '../domain/assistant_models.dart';

enum AssistantPhase { idle, streaming, done, failed }

class AssistantPanelState {
  const AssistantPanelState({
    this.open = false,
    this.phase = AssistantPhase.idle,
    this.task = AssistantTaskKind.generateQuery,
    this.providerId,
    this.streamed = '',
    this.reply,
    this.usage,
    this.failure,
    this.prompt = '',
    this.baseText = '',
  });

  final bool open;
  final AssistantPhase phase;
  final AssistantTaskKind task;
  final String? providerId;
  final String streamed;
  final AssistantReply? reply;
  final AssistantUsageInfo? usage;
  final String? failure;
  final String prompt;

  /// What the reply is diffed against for a fix: the failed statement.
  final String baseText;

  bool get busy => phase == AssistantPhase.streaming;

  AssistantPanelState copyWith({
    bool? open,
    AssistantPhase? phase,
    AssistantTaskKind? task,
    String? providerId,
    String? streamed,
    AssistantReply? reply,
    bool clearReply = false,
    AssistantUsageInfo? usage,
    String? failure,
    bool clearFailure = false,
    String? prompt,
    String? baseText,
  }) => AssistantPanelState(
    open: open ?? this.open,
    phase: phase ?? this.phase,
    task: task ?? this.task,
    providerId: providerId ?? this.providerId,
    streamed: streamed ?? this.streamed,
    reply: clearReply ? null : (reply ?? this.reply),
    usage: clearReply ? null : (usage ?? this.usage),
    failure: clearFailure ? null : (failure ?? this.failure),
    prompt: prompt ?? this.prompt,
    baseText: baseText ?? this.baseText,
  );
}

final assistantPanelProvider =
    NotifierProvider.family<
      AssistantPanelController,
      AssistantPanelState,
      String
    >(AssistantPanelController.new);

/// Never runs a statement: the reply is only held until the host applies or
/// drops it (D6).
class AssistantPanelController extends Notifier<AssistantPanelState> {
  AssistantPanelController(this.tabId);

  final String tabId;
  StreamSubscription<AssistantEvent>? _sub;
  Completer<void>? _done;

  @override
  AssistantPanelState build() {
    ref.onDispose(() => unawaited(_sub?.cancel()));
    return const AssistantPanelState();
  }

  void open() => state = state.copyWith(open: true);

  void close() {
    _stop();
    state = state.copyWith(
      open: false,
      phase: AssistantPhase.idle,
      clearReply: true,
      clearFailure: true,
      streamed: '',
    );
  }

  void setPrompt(String text) => state = state.copyWith(prompt: text);

  void selectProvider(String id) => state = state.copyWith(providerId: id);

  Future<void> start(AssistantAsk ask) async {
    if (state.busy) return;
    _stop();
    state = state.copyWith(
      open: true,
      phase: AssistantPhase.streaming,
      task: ask.task,
      providerId: ask.providerId,
      streamed: '',
      clearReply: true,
      clearFailure: true,
      baseText: ask.queryText,
    );
    final done = _done = Completer<void>();
    _sub = ref
        .read(assistantRepositoryProvider)
        .generate(ask)
        .listen(
          _onEvent,
          onError: (Object e) {
            _fail(e is AssistantFailure ? e.toString() : '$e');
            if (!done.isCompleted) done.complete();
          },
          onDone: () {
            if (state.busy) {
              _fail('The reply ended before it was complete.');
            }
            if (!done.isCompleted) done.complete();
          },
        );
    await done.future;
  }

  void _onEvent(AssistantEvent e) {
    state = switch (e) {
      AssistantDelta() => state.copyWith(streamed: state.streamed + e.text),
      AssistantReply() => state.copyWith(reply: e, phase: AssistantPhase.done),
      AssistantUsageInfo() => state.copyWith(usage: e),
    };
  }

  void _fail(String message) =>
      state = state.copyWith(phase: AssistantPhase.failed, failure: message);

  void cancel() {
    if (!state.busy) return;
    _stop();
    state = state.copyWith(
      phase: AssistantPhase.idle,
      streamed: '',
      failure: 'Cancelled.',
    );
  }

  /// Drops the reply once the host applied or rejected it.
  void dismissReply() => state = state.copyWith(
    phase: AssistantPhase.idle,
    clearReply: true,
    streamed: '',
  );

  void _stop() {
    final sub = _sub;
    _sub = null;
    if (_done case final d? when !d.isCompleted) d.complete();
    if (sub != null) unawaited(sub.cancel());
  }
}
