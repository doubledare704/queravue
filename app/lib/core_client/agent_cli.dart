import 'dart:convert';
import 'dart:io';

import '../features/agent/domain/agent_models.dart';

typedef AgentCommandRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

class AgentCliException implements Exception {
  AgentCliException(this.message);

  final String message;

  @override
  String toString() => 'AgentCliException: $message';
}

abstract interface class AgentCli {
  Future<AgentInstallStatus> status();

  Future<void> install();

  Future<void> uninstall();

  Future<void> start();

  /// The version of the bundled core, or null when it cannot be read.
  Future<String?> version();
}

class ProcessAgentCli implements AgentCli {
  ProcessAgentCli({
    required this.resolveBinary,
    AgentCommandRunner? runner,
    this.timeout = const Duration(seconds: 15),
  }) : _runner = runner ?? _run;

  final String Function() resolveBinary;
  final Duration timeout;
  final AgentCommandRunner _runner;

  static Future<ProcessResult> _run(
    String executable,
    List<String> arguments,
  ) => Process.run(executable, arguments);

  @override
  Future<AgentInstallStatus> status() async {
    final out = await _invoke(['status', '--json']);
    try {
      final decoded = jsonDecode(out);
      if (decoded is! Map<String, Object?>) {
        throw const FormatException('not an object');
      }
      return AgentInstallStatus.fromJson(decoded);
    } on FormatException catch (e) {
      throw AgentCliException('unreadable agent status: ${e.message}');
    }
  }

  @override
  Future<void> install() => _invoke(['install', '--json']);

  @override
  Future<void> uninstall() => _invoke(['uninstall', '--json']);

  @override
  Future<void> start() => _invoke(['start']);

  @override
  Future<String?> version() async {
    try {
      final result = await _runner(resolveBinary(), [
        '--version',
      ]).timeout(timeout);
      // queravued prints its version to stderr.
      final version = '${result.stderr}'.trim();
      return result.exitCode == 0 && version.isNotEmpty ? version : null;
    } on Exception {
      return null;
    }
  }

  Future<String> _invoke(List<String> arguments) async {
    final binary = resolveBinary();
    final ProcessResult result;
    try {
      result = await _runner(binary, ['agent', ...arguments]).timeout(timeout);
    } on ProcessException catch (e) {
      throw AgentCliException('cannot run $binary: ${e.message}');
    }
    if (result.exitCode != 0) {
      throw AgentCliException(
        _coreError('${result.stderr}') ??
            'agent ${arguments.first} exited with ${result.exitCode}',
      );
    }
    return '${result.stdout}';
  }

  static String? _coreError(String stderr) {
    const prefix = 'queravued: ';
    for (final line in const LineSplitter().convert(stderr).reversed) {
      if (line.startsWith(prefix)) return line.substring(prefix.length);
    }
    return null;
  }
}
