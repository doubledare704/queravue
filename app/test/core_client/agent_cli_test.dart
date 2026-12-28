import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/agent_cli.dart';

void main() {
  late List<List<String>> invocations;

  ProcessAgentCli cli(ProcessResult result) => ProcessAgentCli(
    resolveBinary: () => '/app/queravued',
    runner: (exe, args) async {
      expect(exe, '/app/queravued');
      invocations.add(args);
      return result;
    },
  );

  setUp(() => invocations = []);

  test('version reads stderr, and is null when the binary fails', () async {
    expect(await cli(ProcessResult(1, 0, '', '1.2.3\n')).version(), '1.2.3');
    expect(await cli(ProcessResult(1, 2, '', 'boom')).version(), isNull);
    expect(invocations.first, ['--version']);
  });

  test('status parses the --json output', () async {
    final status = await cli(
      ProcessResult(
        1,
        0,
        '{"registered":true,"running":true,"binary_missing":false,'
            '"version":"1.2.3","protocol_version":15,"pid":9}',
        '',
      ),
    ).status();

    expect(invocations.single, ['agent', 'status', '--json']);
    expect(status.registered, isTrue);
    expect(status.version, '1.2.3');
    expect(status.protocolVersion, 15);
  });

  test('status reads the nested descriptor of the core CLI', () async {
    final status = await cli(
      ProcessResult(
        1,
        0,
        '{"running":true,"descriptor":{"pid":9,"version":"2.0.0",'
            '"protocolVersion":15,"binary":"/b","mode":"agent"}}',
        '',
      ),
    ).status();

    expect(status.running, isTrue);
    expect(status.version, '2.0.0');
    expect(status.protocolVersion, 15);
    expect(status.pid, 9);
    expect(status.binaryPath, '/b');
  });

  test('status derives binary missing from the state name', () async {
    final status = await cli(
      ProcessResult(1, 0, '{"state":"binary_missing"}', ''),
    ).status();

    expect(status.binaryMissing, isTrue);
    expect(status.registered, isTrue);
  });

  test('install, uninstall and start map to subcommands', () async {
    final c = cli(ProcessResult(1, 0, '{}', ''));
    await c.install();
    await c.uninstall();
    await c.start();

    expect(invocations, [
      ['agent', 'install', '--json'],
      ['agent', 'uninstall', '--json'],
      ['agent', 'start'],
    ]);
  });

  test('a refused install carries the message of the core', () async {
    await expectLater(
      cli(ProcessResult(1, 1, '', 'log line\nqueravued: move Queravue\n'))
          .install(),
      throwsA(
        isA<AgentCliException>().having(
          (e) => e.message,
          'message',
          'move Queravue',
        ),
      ),
    );
  });

  test('a failing command and unreadable output throw', () async {
    await expectLater(
      cli(ProcessResult(1, 2, '', 'boom')).status(),
      throwsA(isA<AgentCliException>()),
    );
    await expectLater(
      cli(ProcessResult(1, 0, 'not json', '')).status(),
      throwsA(isA<AgentCliException>()),
    );
  });
}
