import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import 'agent_cli.dart';
import 'agent_descriptor.dart';
import 'core_connection.dart';
import 'core_launcher.dart';
import 'gen/queravue/v1/agent.pb.dart' as pb;

const appProtocolVersion = 19;

const agentAlreadyRunningExitCode = 75;

bool isAgentLockTaken(CoreLaunchException e) =>
    e.message.contains('(code $agentAlreadyRunningExitCode)');

class AgentSkew {
  const AgentSkew({required this.activeRuns, required this.agentProtocol});

  final int activeRuns;
  final int agentProtocol;
}

abstract interface class AgentAttachControl {
  AgentSkew? get skew;

  Stream<AgentSkew?> get skewChanges;

  Future<void> cancelRunsAndUpdate();

  set agentStartPaused(bool paused);
}

class AgentProbeResult {
  const AgentProbeResult({
    required this.protocolVersion,
    required this.version,
    required this.activeRuns,
  });

  final int protocolVersion;
  final String version;
  final int activeRuns;
}

abstract interface class AgentProbe {
  Future<AgentProbeResult?> probe(CoreHandle handle);

  Future<void> stop(CoreHandle handle, {required bool drain});
}

class GrpcAgentProbe implements AgentProbe {
  GrpcAgentProbe(this._connector);

  final CoreConnector _connector;

  @override
  Future<AgentProbeResult?> probe(CoreHandle handle) async {
    final conn = await _connector(handle);
    try {
      final info = await conn.hello();
      var activeRuns = 0;
      try {
        final status = await conn.agentService.getAgentStatus(
          pb.GetAgentStatusRequest(),
          options: CallOptions(timeout: const Duration(seconds: 3)),
        );
        activeRuns = status.activeRuns;
      } on GrpcError {
        activeRuns = 0;
      }
      return AgentProbeResult(
        protocolVersion: info.protocolVersion,
        version: info.version,
        activeRuns: activeRuns,
      );
    } on Object {
      return null;
    } finally {
      await _closeQuietly(conn);
    }
  }

  @override
  Future<void> stop(CoreHandle handle, {required bool drain}) async {
    final conn = await _connector(handle);
    try {
      await conn.agentService.stopAgent(
        pb.StopAgentRequest(drain: drain),
        options: CallOptions(timeout: const Duration(seconds: 5)),
      );
    } on GrpcError {
      // The agent may exit before it answers.
    } finally {
      await _closeQuietly(conn);
    }
  }

  static Future<void> _closeQuietly(CoreConnection conn) async {
    try {
      await conn.close().timeout(const Duration(seconds: 1));
    } on Object {
      // Channel already broken.
    }
  }
}

class AgentHandle implements CoreHandle {
  AgentHandle({
    required this.pid,
    required this.socketPath,
    required this.token,
  });

  final _detached = Completer<int>();

  @override
  final int pid;

  @override
  final String socketPath;

  @override
  final String token;

  @override
  Future<int> get exitCode => _detached.future;

  @override
  Future<void> kill() async => _detach();

  @override
  Future<void> shutdown({
    Duration timeout = const Duration(seconds: 3),
  }) async => _detach();

  void _detach() {
    if (!_detached.isCompleted) _detached.complete(0);
  }
}

class AgentLauncher implements CoreLauncher, AgentAttachControl {
  AgentLauncher({
    required this._runFiles,
    required this._probe,
    required this._cli,
    required CoreLauncher childLauncher,
    required this._bundledBinary,
    this.disabled = false,
    this.protocolVersion = appProtocolVersion,
    this.serviceStartWait = const Duration(seconds: 5),
    this.pollInterval = const Duration(milliseconds: 100),
    this.maxLockRetries = 3,
  }) : _child = childLauncher;

  final AgentRunFiles _runFiles;
  final AgentProbe _probe;
  final AgentCli _cli;
  final CoreLauncher _child;
  final String Function() _bundledBinary;
  late final Future<String?> _bundledVersion = _cli.version();

  final bool disabled;
  final int protocolVersion;
  final Duration serviceStartWait;
  final Duration pollInterval;
  final int maxLockRetries;

  final _skewController = StreamController<AgentSkew?>.broadcast();
  AgentSkew? _skew;
  AgentHandle? _skewedHandle;
  bool _agentStartPaused = false;

  @override
  AgentSkew? get skew => _skew;

  @override
  Stream<AgentSkew?> get skewChanges => _skewController.stream;

  @override
  set agentStartPaused(bool paused) => _agentStartPaused = paused;

  @override
  Future<CoreHandle> launch() async {
    if (disabled) return _child.launch();
    var lockRetries = 0;
    while (true) {
      final attached = await _attach(restartOnSkew: true);
      if (attached != null) return attached;
      if (!_agentStartPaused && await _isRegistered()) {
        final started = await _startAndAttach();
        if (started != null) return started;
      }
      try {
        return await _child.launch();
      } on CoreLaunchException catch (e) {
        if (!isAgentLockTaken(e)) rethrow;
        if (++lockRetries > maxLockRetries) {
          throw CoreLaunchException(
            'another core holds the agent lock but did not answer',
          );
        }
      }
    }
  }

  @override
  Future<void> cancelRunsAndUpdate() async {
    final handle = _skewedHandle;
    if (handle == null) return;
    await _probe.stop(handle, drain: false);
    _setSkew(null);
  }

  Future<AgentHandle?> _startAndAttach() async {
    try {
      await _cli.start();
    } on AgentCliException {
      return null;
    }
    final deadline = DateTime.now().add(serviceStartWait);
    while (DateTime.now().isBefore(deadline)) {
      final attached = await _attach(restartOnSkew: false);
      if (attached != null) return attached;
      await Future<void>.delayed(pollInterval);
    }
    return null;
  }

  Future<bool> _isRegistered() async {
    try {
      return (await _cli.status()).registered;
    } on AgentCliException {
      return false;
    }
  }

  Future<AgentHandle?> _attach({required bool restartOnSkew}) async {
    final descriptor = await _runFiles.readDescriptor();
    final token = await _runFiles.readToken();
    if (descriptor == null || token == null || !descriptor.isAgent) return null;
    final handle = AgentHandle(
      pid: descriptor.pid,
      socketPath: descriptor.socketPath,
      token: token,
    );
    final result = await _probe.probe(handle);
    if (result == null) return null;
    final bundled = await _bundledVersion;
    // An update can keep the protocol, so the old binary is told by version.
    if (result.protocolVersion == protocolVersion &&
        (bundled == null || result.version == bundled)) {
      _skewedHandle = null;
      _setSkew(null);
      return handle;
    }
    if (result.activeRuns > 0) {
      _skewedHandle = handle;
      _setSkew(
        AgentSkew(
          activeRuns: result.activeRuns,
          agentProtocol: result.protocolVersion,
        ),
      );
      throw CoreLaunchException(
        'agent update pending: ${result.activeRuns} run(s) active',
      );
    }
    if (restartOnSkew) await _restartAgent(handle, descriptor);
    return null;
  }

  Future<void> _restartAgent(AgentHandle handle, AgentDescriptor old) async {
    await _probe.stop(handle, drain: false);
    final deadline = DateTime.now().add(serviceStartWait);
    while (DateTime.now().isBefore(deadline)) {
      if (await _probe.probe(handle) == null) break;
      await Future<void>.delayed(pollInterval);
    }
    if (old.binaryPath.isNotEmpty &&
        !sameBinaryPath(old.binaryPath, _bundledBinary())) {
      try {
        await _cli.install();
      } on AgentCliException {
        // The next launch retries through the service manager.
      }
    }
  }

  void _setSkew(AgentSkew? value) {
    final changed =
        (_skew == null) != (value == null) ||
        _skew?.activeRuns != value?.activeRuns;
    _skew = value;
    if (changed && !_skewController.isClosed) _skewController.add(value);
  }
}

/// Windows paths differ by case and by `/` versus `\` for the same file.
@visibleForTesting
bool sameBinaryPath(String a, String b, {bool? windows}) {
  if (!(windows ?? Platform.isWindows)) return a == b;
  String normal(String p) => p.replaceAll('/', r'\').toLowerCase();
  return normal(a) == normal(b);
}

final agentCliProvider = Provider<AgentCli>(
  (ref) => ProcessAgentCli(resolveBinary: ProcessCoreLauncher().resolveBinary),
);

final agentLauncherProvider = Provider<AgentLauncher>((ref) {
  final child = ProcessCoreLauncher();
  final launcher = AgentLauncher(
    runFiles: DirectoryAgentRunFiles(
      defaultAgentRunDir(
        operatingSystem: Platform.operatingSystem,
        environment: Platform.environment,
      ),
    ),
    probe: GrpcAgentProbe(GrpcCoreConnection.connect),
    cli: ref.watch(agentCliProvider),
    childLauncher: child,
    bundledBinary: child.resolveBinary,
    disabled: Platform.environment['QUERAVUE_AGENT'] == 'off',
  );
  return launcher;
});

final agentAttachControlProvider = Provider<AgentAttachControl>(
  (ref) => ref.watch(agentLauncherProvider),
);
