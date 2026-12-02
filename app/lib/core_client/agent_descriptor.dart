import 'dart:convert';
import 'dart:io';

class AgentDescriptor {
  const AgentDescriptor({
    required this.pid,
    required this.socketPath,
    required this.version,
    required this.protocolVersion,
    required this.binaryPath,
    required this.mode,
  });

  factory AgentDescriptor.fromJson(Map<String, Object?> json) {
    final socketPath = json['socket_path'];
    if (socketPath is! String || socketPath.isEmpty) {
      throw const FormatException('agent descriptor has no socket_path');
    }
    return AgentDescriptor(
      pid: (json['pid'] as num?)?.toInt() ?? 0,
      socketPath: socketPath,
      version: json['version'] as String? ?? '',
      protocolVersion: (json['protocol_version'] as num?)?.toInt() ?? 0,
      binaryPath: json['binary_path'] as String? ?? '',
      mode: json['mode'] as String? ?? '',
    );
  }

  final int pid;
  final String socketPath;
  final String version;
  final int protocolVersion;
  final String binaryPath;
  final String mode;
}

abstract interface class AgentRunFiles {
  Future<AgentDescriptor?> readDescriptor();

  Future<String?> readToken();
}

class DirectoryAgentRunFiles implements AgentRunFiles {
  DirectoryAgentRunFiles(this.runDir);

  static const descriptorFileName = 'agent.json';
  static const tokenFileName = 'agent.token';

  final String runDir;

  @override
  Future<AgentDescriptor?> readDescriptor() async {
    final text = await _readText(descriptorFileName);
    if (text == null) return null;
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map<String, Object?>) return null;
      return AgentDescriptor.fromJson(decoded);
    } on FormatException {
      return null;
    }
  }

  @override
  Future<String?> readToken() async {
    final text = (await _readText(tokenFileName))?.trim();
    return text == null || text.isEmpty ? null : text;
  }

  Future<String?> _readText(String name) async {
    try {
      return await File('$runDir${Platform.pathSeparator}$name').readAsString();
    } on FileSystemException {
      return null;
    }
  }
}

String defaultAgentRunDir({
  required String operatingSystem,
  required Map<String, String> environment,
}) {
  final override = environment['QUERAVUE_CONFIG_DIR'];
  if (override != null && override.isNotEmpty) return '$override/run';
  switch (operatingSystem) {
    case 'windows':
      final base = environment['LOCALAPPDATA'] ?? '';
      return '$base\\Queravue\\run';
    case 'linux':
      final runtime = environment['XDG_RUNTIME_DIR'];
      if (runtime != null && runtime.isNotEmpty) {
        return '$runtime/queravue/run';
      }
      final config =
          environment['XDG_CONFIG_HOME'] ?? '${environment['HOME']}/.config';
      return '$config/Queravue/run';
    default:
      return '${environment['HOME']}/Library/Application Support/Queravue/run';
  }
}
