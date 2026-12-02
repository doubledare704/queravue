import 'package:flutter/foundation.dart';

enum AgentRunMode { unspecified, child, agent }

enum ServiceManagerState {
  unspecified,
  notRegistered,
  registered,
  binaryMissing,
}

@immutable
class AgentInstallStatus {
  const AgentInstallStatus({
    required this.registered,
    required this.running,
    this.binaryMissing = false,
    this.version = '',
    this.protocolVersion = 0,
    this.pid = 0,
    this.binaryPath = '',
  });

  factory AgentInstallStatus.fromJson(Map<String, Object?> json) {
    final descriptor = json['descriptor'];
    final d = descriptor is Map<String, Object?>
        ? descriptor
        : const <String, Object?>{};
    final state = json['state'] as String? ?? '';
    final binaryMissing =
        json['binary_missing'] as bool? ?? state == 'binary_missing';
    return AgentInstallStatus(
      registered:
          json['registered'] as bool? ??
          (state == 'registered' || binaryMissing),
      running: json['running'] as bool? ?? false,
      binaryMissing: binaryMissing,
      version: d['version'] as String? ?? json['version'] as String? ?? '',
      protocolVersion:
          (d['protocolVersion'] as num? ?? json['protocol_version'] as num?)
              ?.toInt() ??
          0,
      pid: (d['pid'] as num? ?? json['pid'] as num?)?.toInt() ?? 0,
      binaryPath:
          d['binary'] as String? ?? json['binary_path'] as String? ?? '',
    );
  }

  static const notInstalled = AgentInstallStatus(
    registered: false,
    running: false,
  );

  final bool registered;
  final bool running;
  final bool binaryMissing;
  final String version;
  final int protocolVersion;
  final int pid;
  final String binaryPath;
}

@immutable
class AgentProcessStatus {
  const AgentProcessStatus({
    required this.runMode,
    required this.pid,
    required this.coreVersion,
    required this.protocolVersion,
    required this.serviceManagerState,
    required this.schedulerRunning,
    required this.activeRuns,
    this.startedAt,
    this.nextFireAt,
  });

  final AgentRunMode runMode;
  final int pid;
  final DateTime? startedAt;
  final String coreVersion;
  final int protocolVersion;
  final ServiceManagerState serviceManagerState;
  final bool schedulerRunning;
  final int activeRuns;
  final DateTime? nextFireAt;
}
