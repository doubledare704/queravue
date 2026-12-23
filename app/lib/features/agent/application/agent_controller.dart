import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/agent_cli.dart';
import '../../../core_client/agent_launcher.dart';
import '../../core_status/core_status_controller.dart';
import '../data/agent_repository.dart';
import '../domain/agent_models.dart';

enum AgentPhase {
  idle,
  enabling,
  draining,
  awaitingDisableDecision,
  restarting,
}

@immutable
class AgentState {
  const AgentState({
    this.install = AgentInstallStatus.notInstalled,
    this.process,
    this.skew,
    this.phase = AgentPhase.idle,
    this.error,
  });

  final AgentInstallStatus install;
  final AgentProcessStatus? process;
  final AgentSkew? skew;
  final AgentPhase phase;
  final String? error;

  bool get enabled => install.registered;
  bool get running => process?.runMode == AgentRunMode.agent || install.running;
  bool get binaryMissing => install.binaryMissing;
  String get version => process?.coreVersion ?? install.version;
  int get activeRuns => process?.activeRuns ?? 0;

  AgentState copyWith({
    AgentInstallStatus? install,
    AgentProcessStatus? process,
    bool clearProcess = false,
    AgentSkew? skew,
    bool clearSkew = false,
    AgentPhase? phase,
    String? error,
    bool clearError = false,
  }) => AgentState(
    install: install ?? this.install,
    process: clearProcess ? null : (process ?? this.process),
    skew: clearSkew ? null : (skew ?? this.skew),
    phase: phase ?? this.phase,
    error: clearError ? null : (error ?? this.error),
  );
}

class AgentTimings {
  const AgentTimings({
    this.drainWait = const Duration(seconds: 60),
    this.drainGrace = const Duration(seconds: 5),
    this.pollInterval = const Duration(milliseconds: 500),
  });

  final Duration drainWait;
  final Duration drainGrace;
  final Duration pollInterval;
}

final agentTimingsProvider = Provider<AgentTimings>(
  (ref) => const AgentTimings(),
);

class AgentController extends Notifier<AgentState> {
  @override
  AgentState build() {
    final control = ref.watch(agentAttachControlProvider);
    final sub = control.skewChanges.listen((skew) {
      state = skew == null
          ? state.copyWith(clearSkew: true)
          : state.copyWith(skew: skew);
    });
    ref.onDispose(sub.cancel);
    ref.listen(coreStatusProvider, (_, _) => unawaited(refresh()));
    Future.microtask(refresh);
    return AgentState(skew: control.skew);
  }

  AgentRepository get _repository => ref.read(agentRepositoryProvider);
  AgentAttachControl get _control => ref.read(agentAttachControlProvider);
  AgentTimings get _timings => ref.read(agentTimingsProvider);

  Future<void> refresh() async {
    final install = await _repository.installStatus();
    final process = await _repository.processStatus();
    if (!ref.mounted) return;
    state = state.copyWith(
      install: install,
      process: process,
      clearProcess: process == null,
    );
  }

  Future<void> enable() async {
    state = state.copyWith(phase: AgentPhase.enabling, clearError: true);
    try {
      await _repository.install();
      await _repository.stop(drain: true);
    } on AgentCliException catch (e) {
      state = state.copyWith(error: e.message);
    } on Object catch (e) {
      state = state.copyWith(error: '$e');
    }
    await _finish();
  }

  Future<void> disable() async {
    _control.agentStartPaused = true;
    state = state.copyWith(phase: AgentPhase.draining, clearError: true);
    final waitSeconds = _timings.drainWait.inSeconds;
    await _repository.stop(drain: true, waitSeconds: waitSeconds);
    if (await _agentGoneWithin(_timings.drainWait + _timings.drainGrace)) {
      await _unregister();
      return;
    }
    if (!ref.mounted) return;
    await refresh();
    state = state.copyWith(phase: AgentPhase.awaitingDisableDecision);
  }

  Future<void> disableNow() async {
    state = state.copyWith(phase: AgentPhase.draining);
    await _repository.stop(drain: false);
    await _agentGoneWithin(_timings.drainGrace);
    await _unregister();
  }

  Future<void> keepRunning() async {
    _control.agentStartPaused = false;
    await _finish();
  }

  Future<void> restart() async {
    state = state.copyWith(phase: AgentPhase.restarting, clearError: true);
    await _repository.stop(
      drain: true,
      waitSeconds: _timings.drainWait.inSeconds,
    );
    await _finish();
  }

  Future<void> waitForRunToFinish() async {}

  Future<void> cancelRunsAndUpdate() async {
    state = state.copyWith(phase: AgentPhase.restarting);
    await _control.cancelRunsAndUpdate();
    await _finish();
  }

  Future<void> _unregister() async {
    try {
      await _repository.uninstall();
    } on Object catch (e) {
      state = state.copyWith(error: '$e');
    }
    _control.agentStartPaused = false;
    await _finish();
  }

  Future<void> _finish() async {
    if (!ref.mounted) return;
    state = state.copyWith(phase: AgentPhase.idle);
    await refresh();
  }

  Future<bool> _agentGoneWithin(Duration limit) async {
    final deadline = DateTime.now().add(limit);
    while (true) {
      final process = await _repository.processStatus();
      if (process == null || process.runMode != AgentRunMode.agent) return true;
      if (!DateTime.now().isBefore(deadline)) return false;
      await Future<void>.delayed(_timings.pollInterval);
    }
  }
}

final agentControllerProvider = NotifierProvider<AgentController, AgentState>(
  AgentController.new,
);
