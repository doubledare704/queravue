import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

typedef AgentLogReveal = Future<void> Function();

String defaultAgentLogDir({
  required String operatingSystem,
  required Map<String, String> environment,
}) {
  for (final key in const ['QUERAVUE_STATE_DIR', 'QUERAVUE_CONFIG_DIR']) {
    final override = environment[key];
    if (override != null && override.isNotEmpty) return '$override/logs';
  }
  switch (operatingSystem) {
    case 'windows':
      return '${environment['USERPROFILE'] ?? ''}\\AppData\\Local\\Queravue\\logs';
    case 'linux':
      final state = environment['XDG_STATE_HOME'];
      final base = state != null && state.isNotEmpty
          ? state
          : '${environment['HOME']}/.local/state';
      return '$base/Queravue/logs';
    default:
      return '${environment['HOME']}/Library/Application Support/Queravue/logs';
  }
}

final agentLogRevealProvider = Provider<AgentLogReveal>(
  (ref) => () async {
    final dir = defaultAgentLogDir(
      operatingSystem: Platform.operatingSystem,
      environment: Platform.environment,
    );
    final (command, args) = switch (Platform.operatingSystem) {
      'macos' => ('open', [dir]),
      'windows' => ('explorer', [dir]),
      _ => ('xdg-open', [dir]),
    };
    await Process.run(command, args);
  },
);
