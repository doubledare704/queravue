import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/agent_descriptor.dart';

typedef AgentLogReveal = Future<void> Function();

final agentLogRevealProvider = Provider<AgentLogReveal>(
  (ref) => () async {
    final dir = defaultAgentRunDir(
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
