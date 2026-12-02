import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/agent_launcher.dart';
import 'package:queravue/features/agent/application/agent_controller.dart';
import 'package:queravue/features/agent/data/agent_repository.dart';
import 'package:queravue/features/agent/domain/agent_models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/core_client/core_supervisor.dart';

import '../../support/fakes.dart';

class _StatusStub extends CoreStatusController {
  @override
  CoreStatus build() => const CoreStarting();
}

AgentProcessStatus _process({
  AgentRunMode mode = AgentRunMode.agent,
  int activeRuns = 0,
}) => AgentProcessStatus(
  runMode: mode,
  pid: 1,
  coreVersion: '1.0.0',
  protocolVersion: appProtocolVersion,
  serviceManagerState: ServiceManagerState.registered,
  schedulerRunning: true,
  activeRuns: activeRuns,
);

void main() {
  late FakeAgentRepository repository;
  late FakeAgentAttachControl control;
  late ProviderContainer container;

  setUp(() {
    repository = FakeAgentRepository();
    control = FakeAgentAttachControl();
    container = ProviderContainer(
      overrides: [
        agentRepositoryProvider.overrideWithValue(repository),
        agentAttachControlProvider.overrideWithValue(control),
        coreStatusProvider.overrideWith(_StatusStub.new),
        agentTimingsProvider.overrideWithValue(
          const AgentTimings(
            drainWait: Duration(milliseconds: 30),
            drainGrace: Duration(milliseconds: 10),
            pollInterval: Duration(milliseconds: 5),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
  });

  AgentController read() => container.read(agentControllerProvider.notifier);
  AgentState state() => container.read(agentControllerProvider);

  test(
    'refresh reports enabled, running, version and binary missing',
    () async {
      repository
        ..install$ = const AgentInstallStatus(
          registered: true,
          running: true,
          binaryMissing: true,
        )
        ..process$ = _process();
      container.read(agentControllerProvider);

      await read().refresh();

      expect(state().enabled, isTrue);
      expect(state().running, isTrue);
      expect(state().binaryMissing, isTrue);
      expect(state().version, '1.0.0');
    },
  );

  test('enable installs, then hands the running core over', () async {
    container.read(agentControllerProvider);

    await read().enable();

    expect(repository.calls, ['install', 'stop(drain: true, wait: 0)']);
    expect(state().enabled, isTrue);
    expect(state().phase, AgentPhase.idle);
  });

  test('disable drains, stops, then unregisters', () async {
    repository
      ..install$ = const AgentInstallStatus(registered: true, running: true)
      ..process$ = _process();
    repository.onStop = () => repository.process$ = null;
    container.read(agentControllerProvider);

    await read().disable();

    expect(repository.calls, ['stop(drain: true, wait: 0)', 'uninstall']);
    expect(state().enabled, isFalse);
    expect(state().phase, AgentPhase.idle);
    expect(control.paused, isFalse);
  });

  test('a drain that outlasts the wait asks the user', () async {
    repository
      ..install$ = const AgentInstallStatus(registered: true, running: true)
      ..process$ = _process(activeRuns: 1);
    container.read(agentControllerProvider);

    await read().disable();

    expect(state().phase, AgentPhase.awaitingDisableDecision);
    expect(state().activeRuns, 1);
    expect(repository.calls, isNot(contains('uninstall')));
    expect(control.paused, isTrue);
  });

  test(
    'Stop now after the drain stops without draining and unregisters',
    () async {
      repository
        ..install$ = const AgentInstallStatus(registered: true, running: true)
        ..process$ = _process(activeRuns: 1);
      container.read(agentControllerProvider);
      await read().disable();
      repository.onStop = () => repository.process$ = null;

      await read().disableNow();

      expect(repository.calls.last, 'uninstall');
      expect(repository.calls, contains('stop(drain: false, wait: 0)'));
      expect(state().phase, AgentPhase.idle);
      expect(control.paused, isFalse);
    },
  );

  test('keep running lifts the start pause', () async {
    repository.process$ = _process(activeRuns: 1);
    container.read(agentControllerProvider);
    await read().disable();

    await read().keepRunning();

    expect(control.paused, isFalse);
    expect(state().phase, AgentPhase.idle);
    expect(repository.calls, isNot(contains('uninstall')));
  });

  test('restart drains the agent so the supervisor can reattach', () async {
    container.read(agentControllerProvider);

    await read().restart();

    expect(repository.calls, ['stop(drain: true, wait: 0)']);
    expect(state().phase, AgentPhase.idle);
  });

  group('skew', () {
    test('the launcher skew shows up in state and clears', () async {
      container.read(agentControllerProvider);

      control.emitSkew(const AgentSkew(activeRuns: 1, agentProtocol: 14));
      await Future<void>.delayed(Duration.zero);
      expect(state().skew?.activeRuns, 1);

      control.emitSkew(null);
      await Future<void>.delayed(Duration.zero);
      expect(state().skew, isNull);
    });

    test('Wait keeps the skew and cancels nothing', () async {
      container.read(agentControllerProvider);
      control.emitSkew(const AgentSkew(activeRuns: 1, agentProtocol: 14));
      await Future<void>.delayed(Duration.zero);

      await read().waitForRunToFinish();

      expect(control.cancelCalls, 0);
      expect(state().skew, isNotNull);
    });

    test(
      'Cancel the run and update asks the launcher to stop the agent',
      () async {
        container.read(agentControllerProvider);
        control.emitSkew(const AgentSkew(activeRuns: 1, agentProtocol: 14));
        await Future<void>.delayed(Duration.zero);

        await read().cancelRunsAndUpdate();

        expect(control.cancelCalls, 1);
        expect(state().skew, isNull);
        expect(state().phase, AgentPhase.idle);
      },
    );
  });
}
