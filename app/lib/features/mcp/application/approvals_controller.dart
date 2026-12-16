import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core_status/core_status_controller.dart';
import '../../../core_client/core_supervisor.dart';
import '../data/mcp_repository.dart';
import '../domain/mcp_approval.dart';

final mcpAvailableProvider = Provider<bool>((ref) {
  final status = ref.watch(coreStatusProvider);
  return status is CoreConnected && status.info.capabilities.contains('mcp');
});

final approvalsClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

final approvalsBackoffProvider = Provider<Duration Function(int attempt)>(
  (ref) =>
      (attempt) => Duration(seconds: (1 << attempt.clamp(0, 5)).clamp(1, 30)),
);

final approvalsNowProvider = StreamProvider.autoDispose<DateTime>((ref) {
  final clock = ref.watch(approvalsClockProvider);
  return Stream.periodic(const Duration(seconds: 1), (_) => clock());
});

class ApprovalsState {
  const ApprovalsState({
    this.queue = const [],
    this.dialogOpen = false,
    this.submitting = const {},
    this.error,
  });

  final List<ApprovalItem> queue;
  final bool dialogOpen;
  final Set<String> submitting;
  final String? error;

  ApprovalItem? get head => queue.firstOrNull;

  int get pendingCount => queue.where((i) => !i.ended).length;

  bool get headSubmitting =>
      head != null && submitting.contains(head!.request.id);

  bool get canDecide => head != null && !head!.ended && !headSubmitting;

  ApprovalsState copyWith({
    List<ApprovalItem>? queue,
    bool? dialogOpen,
    Set<String>? submitting,
    String? Function()? error,
  }) => ApprovalsState(
    queue: queue ?? this.queue,
    dialogOpen: dialogOpen ?? this.dialogOpen,
    submitting: submitting ?? this.submitting,
    error: error == null ? this.error : error(),
  );
}

const _stableAfter = Duration(seconds: 10);
const _outcomeMemory = 64;

class ApprovalsController extends Notifier<ApprovalsState> {
  StreamSubscription<ApprovalEvent>? _sub;
  Timer? _retry;
  var _attempt = 0;
  var _generation = 0;
  DateTime? _attachedAt;
  final _outcomes = <String, ApprovalOutcome?>{};

  @override
  ApprovalsState build() {
    ref.onDispose(_detach);
    if (ref.watch(mcpAvailableProvider)) {
      Future.microtask(_attach);
    }
    return const ApprovalsState();
  }

  void _attach() {
    if (_sub != null || !ref.mounted || !ref.read(mcpAvailableProvider)) {
      return;
    }
    _attachedAt = ref.read(approvalsClockProvider)();
    try {
      _sub = ref
          .read(mcpRepositoryProvider)
          .watchApprovals()
          .listen(_onEvent, onError: (_) => _lost(), onDone: _lost);
    } catch (_) {
      _lost();
    }
  }

  void _detach() {
    _generation++;
    _retry?.cancel();
    _retry = null;
    _sub?.cancel();
    _sub = null;
  }

  void _lost() {
    _sub?.cancel();
    _sub = null;
    if (!ref.mounted) return;
    final now = ref.read(approvalsClockProvider)();
    if (_attachedAt != null && now.difference(_attachedAt!) > _stableAfter) {
      _attempt = 0;
    }
    _generation++;
    state = state.copyWith(
      queue: const [],
      submitting: const {},
      error: () => null,
    );
    _retry = Timer(ref.read(approvalsBackoffProvider)(_attempt++), () {
      _retry = null;
      _attach();
    });
  }

  void _onEvent(ApprovalEvent event) {
    switch (event) {
      case ApprovalPending(:final request):
        final queue = [
          for (final i in state.queue)
            if (i.request.id != request.id) i,
          ApprovalItem(request),
        ];
        state = state.copyWith(queue: queue);
      case ApprovalResolved(:final id, :final outcome):
        _remember(id, outcome);
        if (state.submitting.contains(id)) return;
        state = state.copyWith(
          queue: [
            for (final i in state.queue)
              if (i.request.id != id || i.ended) i else i.endedWith(outcome),
          ],
        );
    }
  }

  void _remember(String id, ApprovalOutcome? outcome) {
    _outcomes[id] = outcome;
    if (_outcomes.length > _outcomeMemory) {
      _outcomes.remove(_outcomes.keys.first);
    }
  }

  Future<void> decide(String id, {required bool approve}) async {
    final item = state.queue.where((i) => i.request.id == id).firstOrNull;
    if (item == null || item.ended || state.submitting.contains(id)) return;
    final now = ref.read(approvalsClockProvider)();
    if (approve && item.request.remaining(now) == Duration.zero) return;
    final generation = _generation;
    _outcomes.remove(id);
    state = state.copyWith(
      submitting: {...state.submitting, id},
      error: () => null,
    );
    bool? applied;
    Object? failure;
    try {
      applied = await ref
          .read(mcpRepositoryProvider)
          .decide(id, approve: approve);
    } catch (e) {
      failure = e;
    }
    if (!ref.mounted || generation != _generation) return;
    final submitting = {...state.submitting}..remove(id);
    final queue = [
      for (final i in state.queue)
        if (i.request.id != id)
          i
        else if (applied ?? false)
          null
        else if (applied == false || _outcomes.containsKey(id))
          i.endedWith(_outcomes[id])
        else
          i,
    ].nonNulls.toList();
    state = state.copyWith(
      queue: queue,
      submitting: submitting,
      error: failure == null
          ? null
          : () => 'Could not send the decision: $failure',
    );
  }

  void dismiss(String id) {
    state = state.copyWith(
      queue: [
        for (final i in state.queue)
          if (i.request.id != id || !i.ended) i,
      ],
    );
  }

  void setDialogOpen(bool open) {
    if (!ref.mounted || state.dialogOpen == open) return;
    state = state.copyWith(dialogOpen: open);
  }
}

final approvalsProvider = NotifierProvider<ApprovalsController, ApprovalsState>(
  ApprovalsController.new,
);
