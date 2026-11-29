import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final enabled = Platform.environment['MONITOR_MEMORY_PERF'] == '1';
  test(
    '10-minute open monitor dashboard keeps app RSS peak within baseline + 30 MiB',
    () async {
      final repoRoot = Directory.current.parent.path;
      final result = await Process.run(
        '$repoRoot/dev/perf-release-monitor.sh',
        const [],
        workingDirectory: repoRoot,
        environment: Platform.environment,
      );
      expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
    },
    skip: !enabled ? 'opt-in: run with MONITOR_MEMORY_PERF=1' : false,
    timeout: const Timeout(Duration(minutes: 15)),
  );
}
