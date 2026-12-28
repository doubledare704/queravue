import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/agent_descriptor.dart';
import 'package:queravue/core_client/agent_launcher.dart';
import 'package:queravue/core_client/core_launcher.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/agent/domain/agent_models.dart';

import '../support/fakes.dart';

final _lockTaken = CoreLaunchException(
  'core exited during startup (code $agentAlreadyRunningExitCode)',
);

void main() {
  late FakeAgentRunFiles files;
  late FakeAgentProbe probe;
  late FakeAgentCli cli;
  late FakeCoreLauncher child;

  AgentLauncher build({bool disabled = false}) => AgentLauncher(
    runFiles: files,
    probe: probe,
    cli: cli,
    childLauncher: child,
    bundledBinary: () => '/app/queravued',
    disabled: disabled,
    serviceStartWait: const Duration(milliseconds: 60),
    pollInterval: const Duration(milliseconds: 5),
  );

  void agentIsRunning(
    AgentDescriptor d, {
    int activeRuns = 0,
    String token = 't1',
  }) {
    files
      ..descriptor = d
      ..token = token;
    probe.answers[d.socketPath] = AgentProbeResult(
      protocolVersion: d.protocolVersion,
      version: d.version,
      activeRuns: activeRuns,
    );
  }

  setUp(() {
    files = FakeAgentRunFiles();
    probe = FakeAgentProbe();
    cli = FakeAgentCli();
    child = FakeCoreLauncher();
  });

  group('discovery', () {
    test('attaches to a running agent with the token from the file', () async {
      final d = fakeAgentDescriptor();
      agentIsRunning(d, token: 'secret');

      final handle = await build().launch();

      expect(handle.socketPath, d.socketPath);
      expect(handle.token, 'secret');
      expect(handle.pid, d.pid);
      expect(child.handles, isEmpty);
      expect(cli.starts, 0);
    });

    test('kill and shutdown only detach', () async {
      agentIsRunning(fakeAgentDescriptor());
      final handle = await build().launch();

      await handle.kill();
      await handle.shutdown();

      expect(await handle.exitCode, 0);
      expect(probe.stops, isEmpty);
    });

    test('QUERAVUE_AGENT=off skips discovery', () async {
      agentIsRunning(fakeAgentDescriptor());
      cli.installStatus = const AgentInstallStatus(
        registered: true,
        running: true,
      );

      await build(disabled: true).launch();

      expect(child.handles, hasLength(1));
      expect(probe.probedTokens, isEmpty);
      expect(cli.starts, 0);
    });

    test(
      'a stale descriptor that does not answer falls through to a child',
      () async {
        files
          ..descriptor = fakeAgentDescriptor()
          ..token = 'old';

        await build().launch();

        expect(child.handles, hasLength(1));
      },
    );

    test(
      'a registered agent that is not answering is started and attached',
      () async {
        cli
          ..installStatus = const AgentInstallStatus(
            registered: true,
            running: false,
          )
          ..onStart = () =>
              agentIsRunning(fakeAgentDescriptor(), token: 'fresh');

        final handle = await build().launch();

        expect(cli.starts, 1);
        expect(handle.token, 'fresh');
        expect(child.handles, isEmpty);
      },
    );

    test('an agent that never appears leads to a spawned child', () async {
      cli.installStatus = const AgentInstallStatus(
        registered: true,
        running: false,
      );

      final handle = await build().launch();

      expect(cli.starts, 1);
      expect(child.handles, hasLength(1));
      expect(handle.pid, child.handles.single.pid);
    });

    test('an unregistered agent is not started', () async {
      await build().launch();

      expect(cli.starts, 0);
      expect(child.handles, hasLength(1));
    });

    test('agent start is skipped while paused', () async {
      cli.installStatus = const AgentInstallStatus(
        registered: true,
        running: false,
      );
      final launcher = build()..agentStartPaused = true;

      await launcher.launch();

      expect(cli.starts, 0);
    });
  });

  group('agent restarts', () {
    test('the next launch reads the new token', () async {
      final d = fakeAgentDescriptor();
      agentIsRunning(d, token: 'one');
      final launcher = build();
      final first = await launcher.launch();

      agentIsRunning(fakeAgentDescriptor(pid: 5000), token: 'two');
      final second = await launcher.launch();

      expect(first.token, 'one');
      expect(second.token, 'two');
      expect(second.socketPath, '/tmp/agent-5000.sock');
    });

    test(
      'the supervisor reattaches after the agent dies and the token changes',
      () async {
        agentIsRunning(fakeAgentDescriptor(), token: 'one');
        final tokens = <String>[];
        final handles = <FakeCoreHandle>[];
        final supervisor = CoreSupervisor(
          launcher: build(),
          connector: (h) async {
            tokens.add(h.token);
            final fake = FakeCoreHandle(handles.length);
            handles.add(fake);
            return FakeCoreConnection(fake);
          },
          backoff: (_) => const Duration(milliseconds: 1),
        )..start();
        addTearDown(supervisor.dispose);
        await supervisor.statusChanges.firstWhere((s) => s is CoreConnected);
        expect(tokens, ['one']);

        agentIsRunning(fakeAgentDescriptor(pid: 5000), token: 'two');
        handles.first.die();
        await supervisor.statusChanges.firstWhere((s) => s is CoreConnected);

        expect(tokens, ['one', 'two']);
      },
    );
  });

  group('lock race', () {
    test('is retried at most 3 times', () async {
      child.failures.addAll([_lockTaken, _lockTaken, null]);

      await build().launch();

      expect(child.handles, hasLength(1));
      expect(child.failures, isEmpty);
    });

    test('gives up after the third retry', () async {
      child.failures.addAll([
        _lockTaken,
        _lockTaken,
        _lockTaken,
        _lockTaken,
        null,
      ]);

      await expectLater(build().launch(), throwsA(isA<CoreLaunchException>()));

      expect(child.failures, hasLength(1));
      expect(child.handles, isEmpty);
    });

    test('rediscovers the agent that won the race', () async {
      child.failures.add(_lockTaken);
      var launches = 0;
      final racing = _OnLaunch(child, () {
        if (++launches == 1) {
          agentIsRunning(fakeAgentDescriptor(), token: 'won');
        }
      });

      final handle = await AgentLauncher(
        runFiles: files,
        probe: probe,
        cli: cli,
        childLauncher: racing,
        bundledBinary: () => '/app/queravued',
      ).launch();

      expect(handle.token, 'won');
      expect(child.handles, isEmpty);
    });

    test('other launch failures are not retried', () async {
      child.failures.add(CoreLaunchException('core binary not found at /x'));

      await expectLater(build().launch(), throwsA(isA<CoreLaunchException>()));
    });
  });

  group('version skew', () {
    test('a mismatch with no active run restarts the agent from the bundled binary', () async {
      agentIsRunning(fakeAgentDescriptor(protocolVersion: 14));
      cli
        ..installStatus = const AgentInstallStatus(
          registered: true,
          running: true,
        )
        ..onStart = () =>
            agentIsRunning(fakeAgentDescriptor(pid: 6000), token: 'new');

      final handle = await build().launch();

      expect(probe.stops, [false]);
      expect(cli.starts, 1);
      expect(handle.token, 'new');
      expect(build().skew, isNull);
    });

    test('the same protocol from another version restarts the agent', () async {
      agentIsRunning(fakeAgentDescriptor());
      cli.bundledVersion = 'newer';

      await build().launch();

      expect(probe.stops, [false]);
      expect(child.handles, hasLength(1));
    });

    test('the bundled version attaches without a restart', () async {
      final d = fakeAgentDescriptor();
      agentIsRunning(d);
      cli.bundledVersion = d.version;

      await build().launch();

      expect(probe.stops, isEmpty);
      expect(child.handles, isEmpty);
    });

    test('re-registers the unit when the old binary path differs', () async {
      agentIsRunning(
        fakeAgentDescriptor(protocolVersion: 14, binaryPath: '/old/queravued'),
      );
      cli.installStatus = const AgentInstallStatus(
        registered: true,
        running: true,
      );

      await build().launch();

      expect(cli.installs, 1);
    });

    test('keeps the unit when the binary path is the same', () async {
      agentIsRunning(fakeAgentDescriptor(protocolVersion: 14));
      cli.installStatus = const AgentInstallStatus(
        registered: true,
        running: true,
      );

      await build().launch();

      expect(cli.installs, 0);
    });

    test(
      'a mismatch with an active run reports the skew and does not attach',
      () async {
        agentIsRunning(fakeAgentDescriptor(protocolVersion: 14), activeRuns: 2);
        final launcher = build();
        final seen = <AgentSkew?>[];
        launcher.skewChanges.listen(seen.add);

        await expectLater(
          launcher.launch(),
          throwsA(isA<CoreLaunchException>()),
        );
        await Future<void>.delayed(Duration.zero);

        expect(launcher.skew?.activeRuns, 2);
        expect(launcher.skew?.agentProtocol, 14);
        expect(probe.stops, isEmpty);
        expect(seen.single?.activeRuns, 2);
      },
    );

    test(
      'Cancel and update stops the agent without draining and clears the skew',
      () async {
        agentIsRunning(fakeAgentDescriptor(protocolVersion: 14), activeRuns: 1);
        final launcher = build();
        await expectLater(
          launcher.launch(),
          throwsA(isA<CoreLaunchException>()),
        );

        await launcher.cancelRunsAndUpdate();

        expect(probe.stops, [false]);
        expect(launcher.skew, isNull);
      },
    );

    test(
      'Wait: once the run ends the next launch restarts the agent',
      () async {
        final d = fakeAgentDescriptor(protocolVersion: 14);
        agentIsRunning(d, activeRuns: 1);
        final launcher = build();
        await expectLater(
          launcher.launch(),
          throwsA(isA<CoreLaunchException>()),
        );

        agentIsRunning(d);
        cli
          ..installStatus = const AgentInstallStatus(
            registered: true,
            running: true,
          )
          ..onStart = () =>
              agentIsRunning(fakeAgentDescriptor(pid: 7000), token: 'new');
        final handle = await launcher.launch();

        expect(handle.token, 'new');
        expect(launcher.skew, isNull);
      },
    );
  });

  group('DirectoryAgentRunFiles', () {
    late Directory dir;
    late DirectoryAgentRunFiles runFiles;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('agent-run-');
      runFiles = DirectoryAgentRunFiles(dir.path);
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('reads descriptor and trimmed token', () async {
      File('${dir.path}/agent.json').writeAsStringSync(
        '{"pid":7,"socket":"/s.sock","version":"1","protocolVersion":15,'
        '"binary":"/b","mode":"agent"}',
      );
      File('${dir.path}/agent.token').writeAsStringSync('abc\n');

      final d = await runFiles.readDescriptor();

      expect(d?.pid, 7);
      expect(d?.socketPath, '/s.sock');
      expect(d?.protocolVersion, 15);
      expect(await runFiles.readToken(), 'abc');
    });

    test('missing, malformed and incomplete files read as absent', () async {
      expect(await runFiles.readDescriptor(), isNull);
      expect(await runFiles.readToken(), isNull);
      File('${dir.path}/agent.json').writeAsStringSync('{not json');
      expect(await runFiles.readDescriptor(), isNull);
      File('${dir.path}/agent.json').writeAsStringSync('{"pid":1}');
      expect(await runFiles.readDescriptor(), isNull);
      File('${dir.path}/agent.token').writeAsStringSync('  \n');
      expect(await runFiles.readToken(), isNull);
    });
  });

  group('defaultAgentRunDir', () {
    test('per operating system', () {
      expect(
        defaultAgentRunDir(
          operatingSystem: 'macos',
          environment: {'HOME': '/Users/u'},
        ),
        '/Users/u/Library/Application Support/Queravue/run',
      );
      expect(
        defaultAgentRunDir(
          operatingSystem: 'linux',
          environment: {'XDG_RUNTIME_DIR': '/run/user/1', 'HOME': '/h'},
        ),
        '/run/user/1/queravue',
      );
      expect(
        defaultAgentRunDir(
          operatingSystem: 'linux',
          environment: {'HOME': '/h'},
        ),
        '/h/.local/state/Queravue/run',
      );
      expect(
        defaultAgentRunDir(
          operatingSystem: 'windows',
          environment: {'USERPROFILE': r'C:\Users\u'},
        ),
        r'C:\Users\u\AppData\Local\Queravue\run',
      );
    });

    test('QUERAVUE_STATE_DIR wins over QUERAVUE_CONFIG_DIR', () {
      expect(
        defaultAgentRunDir(
          operatingSystem: 'linux',
          environment: {
            'QUERAVUE_STATE_DIR': '/state',
            'QUERAVUE_CONFIG_DIR': '/cfg',
            'XDG_RUNTIME_DIR': '/run/user/1',
          },
        ),
        '/state/run',
      );
    });

    test('QUERAVUE_CONFIG_DIR wins', () {
      expect(
        defaultAgentRunDir(
          operatingSystem: 'macos',
          environment: {'QUERAVUE_CONFIG_DIR': '/cfg', 'HOME': '/h'},
        ),
        '/cfg/run',
      );
    });
  });
}

class _OnLaunch implements CoreLauncher {
  _OnLaunch(this._inner, this._before);

  final CoreLauncher _inner;
  final void Function() _before;

  @override
  Future<CoreHandle> launch() async {
    _before();
    return _inner.launch();
  }
}
