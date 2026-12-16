import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../../connections/application/connections_controller.dart';
import '../../connections/domain/cancellation.dart';
import '../../editor/application/editor_tabs.dart';
import '../../editor/data/query_repository.dart';
import '../../workspace/domain/workspace_models.dart';
import '../data/explain_repository.dart';
import '../domain/plan_file.dart';
import '../domain/plan_scene.dart';

const explainEstimate = ExplainMode.EXPLAIN_MODE_ESTIMATE;
const explainAnalyze = ExplainMode.EXPLAIN_MODE_ANALYZE;

typedef PlanSource = ({String connectionId, ExplainTarget target});

final planControllerProvider = NotifierProvider.autoDispose
    .family<PlanController, PlanState, String>(PlanController.new);

class PlanState {
  const PlanState({
    this.modes = const [],
    this.mode,
    this.plan,
    this.problem,
    this.confirmation,
    this.busy = false,
    this.canCancel = false,
    this.file,
  });

  final List<ExplainMode> modes;
  final ExplainMode? mode;
  final PlanScene? plan;
  final String? problem;
  final String? confirmation;
  final bool busy;
  final bool canCancel;
  final FilePath? file;

  bool get isReadOnly => file != null;
}

class PlanController extends Notifier<PlanState> {
  PlanController(this.tabId);

  final String tabId;
  late QueryRepository _queries;
  ExplainTarget? _target;
  String? _engine;
  String? _session;
  CancellationToken? _running;
  Timer? _cancelDelay;
  Future<void>? _nativeCancel;

  @override
  PlanState build() {
    _queries = ref.read(queryRepositoryProvider);
    if (ref.read(editorTabsProvider).tabs.any((tab) => tab.id == tabId)) {
      final link = ref.keepAlive();
      ref.listen(
        editorTabsProvider.select((s) => s.tabs.any((tab) => tab.id == tabId)),
        (_, exists) {
          if (!exists) {
            _running?.cancel();
            link.close();
          }
        },
      );
    }
    ref.onDispose(() {
      _cancelDelay?.cancel();
      _running?.cancel();
      final session = _session;
      if (session != null) unawaited(_close(session));
    });
    return const PlanState();
  }

  Future<void> _close(String session) async {
    try {
      await _queries.closeSession(session);
    } catch (_) {
      // Core may have already closed the session.
    }
  }

  Future<void> load(PlanSource source, ExplainMode preferred) async {
    if (_target != null) return;
    _target = source.target.deepCopy()..freeze();
    _engine = ref
        .read(connectionsControllerProvider)
        .value
        ?.where((profile) => profile.id == source.connectionId)
        .firstOrNull
        ?.engineId;
    state = const PlanState(busy: true);
    try {
      final session = await _queries.openSession(source.connectionId);
      if (!ref.mounted) {
        await _close(session.id);
        return;
      }
      _session = session.id;
      final response = await ref
          .read(explainRepositoryProvider)
          .getOptions(session.id);
      if (!ref.mounted) return;
      final modes = List<ExplainMode>.unmodifiable(
        response.modes
            .where((mode) => mode == explainEstimate || mode == explainAnalyze)
            .toSet(),
      );
      state = PlanState(modes: modes);
      if (modes.contains(preferred)) {
        await run(preferred);
      } else {
        state = PlanState(
          modes: modes,
          problem: modes.isEmpty
              ? 'This connection returned no explain modes.'
              : 'This connection does not support the requested explain mode.',
        );
      }
    } catch (error) {
      if (ref.mounted) state = PlanState(problem: _message(error));
    }
  }

  void showFile(FilePath file, PlanFile saved) {
    if (_target != null) return;
    _target = saved.target;
    _engine = saved.engine;
    state = PlanState(
      mode: saved.mode,
      plan: PlanScene(saved.plan),
      file: file,
    );
  }

  PlanFile? get snapshot {
    final target = _target;
    final scene = state.plan;
    if (target == null || scene == null || state.busy) return null;
    return PlanFile(
      target: target,
      mode: state.mode ?? scene.plan.mode,
      plan: scene.plan,
      engine: _engine,
    );
  }

  Future<void> run(ExplainMode mode) => _run(mode, confirmed: false);

  Future<void> resolveConfirmation(bool confirmed) async {
    if (state.confirmation == null) return;
    if (confirmed) {
      await _run(explainAnalyze, confirmed: true);
    } else {
      state = PlanState(
        modes: state.modes,
        mode: state.plan?.plan.mode,
        plan: state.plan,
      );
    }
  }

  Future<void> _run(ExplainMode mode, {required bool confirmed}) async {
    final target = _target;
    final session = _session;
    if (target == null ||
        session == null ||
        state.busy ||
        !state.modes.contains(mode)) {
      return;
    }
    final modes = state.modes;
    final previousPlan = state.plan;
    final token = CancellationToken();
    _running = token;
    state = PlanState(modes: modes, mode: mode, busy: true);
    _cancelDelay = Timer(const Duration(milliseconds: 300), () {
      state = PlanState(modes: modes, mode: mode, busy: true, canCancel: true);
    });
    PlanScene? plan;
    String? problem;
    String? confirmation;
    try {
      final response = await ref
          .read(explainRepositoryProvider)
          .explain(
            ExplainRequest(
              sessionId: session,
              target: target,
              mode: mode,
              confirmed: confirmed,
            ),
            token,
          );
      if (response.hasPlan()) {
        plan = PlanScene(response.plan);
      } else if (response.hasError()) {
        final error = response.error;
        problem = error.message.isEmpty ? 'Explain failed.' : error.message;
        if (!confirmed &&
            mode == explainAnalyze &&
            error.kind ==
                ExplainErrorKind.EXPLAIN_ERROR_KIND_CONFIRMATION_REQUIRED) {
          confirmation = error.operation.isEmpty ? problem : error.operation;
          problem = null;
        }
      } else {
        problem = 'Core returned an empty explain response.';
      }
    } catch (error) {
      problem = _message(error);
    } finally {
      _cancelDelay?.cancel();
      if (_nativeCancel case final pending?) await pending;
      _nativeCancel = null;
      _running = null;
      if (ref.mounted) {
        state = PlanState(
          modes: modes,
          mode: confirmation == null ? mode : previousPlan?.plan.mode,
          plan: confirmation == null
              ? (token.isCancelled ? null : plan)
              : previousPlan,
          problem: token.isCancelled ? 'Explain cancelled.' : problem,
          confirmation: token.isCancelled ? null : confirmation,
        );
      }
    }
  }

  String? get sessionId => _session;

  String get statement {
    final target = _target;
    if (target == null) return '';
    if (target.hasSql()) return target.sql.text;
    final mongo = target.mongo;
    return '${mongo.database}.${mongo.collection}.${mongo.command}(${mongo.bodyJson})';
  }

  Future<void> cancel() async {
    final session = _session;
    final token = _running;
    if (!state.busy ||
        session == null ||
        token == null ||
        _nativeCancel != null) {
      return;
    }
    _cancelDelay?.cancel();
    state = PlanState(modes: state.modes, mode: state.mode, busy: true);
    final cancel = _nativeCancel = Future<void>.sync(
      () => _queries.cancel(session),
    ).catchError((Object _) {});
    token.cancel();
    await cancel;
  }
}

String _message(Object error) => switch (error) {
  GrpcError(:final message) => message ?? 'Explain request failed.',
  _ => error.toString(),
};
