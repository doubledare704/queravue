import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/agent_cli.dart';
import '../../../core_client/agent_launcher.dart';
import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/agent.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/agent.pbenum.dart' as pbenum;
import '../../../core_client/gen/queravue/v1/core.pbenum.dart' as core_enum;
import '../domain/agent_models.dart';

abstract interface class AgentRepository {
  Future<AgentInstallStatus> installStatus();

  Future<AgentProcessStatus?> processStatus();

  Future<void> install();

  Future<void> uninstall();

  Future<int> stop({required bool drain, int waitSeconds = 0});
}

final agentRepositoryProvider = Provider<AgentRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcAgentRepository(
    connection: () => supervisor.connection,
    cli: ref.watch(agentCliProvider),
  );
});

class GrpcAgentRepository implements AgentRepository {
  GrpcAgentRepository({required this.connection, required this.cli});

  final CoreConnection? Function() connection;
  final AgentCli cli;

  static final _options = CallOptions(timeout: const Duration(seconds: 5));

  @override
  Future<AgentInstallStatus> installStatus() async {
    try {
      return await cli.status();
    } on AgentCliException {
      return AgentInstallStatus.notInstalled;
    }
  }

  @override
  Future<AgentProcessStatus?> processStatus() async {
    final conn = connection();
    if (conn == null) return null;
    try {
      final r = await conn.agentService.getAgentStatus(
        pb.GetAgentStatusRequest(),
        options: _options,
      );
      return AgentProcessStatus(
        runMode: switch (r.runMode) {
          core_enum.RunMode.RUN_MODE_CHILD => AgentRunMode.child,
          core_enum.RunMode.RUN_MODE_AGENT => AgentRunMode.agent,
          _ => AgentRunMode.unspecified,
        },
        pid: r.pid,
        startedAt: r.hasStartedAt() ? r.startedAt.toDateTime() : null,
        coreVersion: r.coreVersion,
        protocolVersion: r.protocolVersion,
        serviceManagerState: switch (r.serviceManagerState) {
          pbenum.ServiceManagerState.SERVICE_MANAGER_STATE_NOT_REGISTERED =>
            ServiceManagerState.notRegistered,
          pbenum.ServiceManagerState.SERVICE_MANAGER_STATE_REGISTERED =>
            ServiceManagerState.registered,
          pbenum.ServiceManagerState.SERVICE_MANAGER_STATE_BINARY_MISSING =>
            ServiceManagerState.binaryMissing,
          _ => ServiceManagerState.unspecified,
        },
        schedulerRunning: r.schedulerRunning,
        activeRuns: r.activeRuns,
        nextFireAt: r.hasNextFireAt() ? r.nextFireAt.toDateTime() : null,
      );
    } on GrpcError {
      return null;
    }
  }

  @override
  Future<void> install() => cli.install();

  @override
  Future<void> uninstall() => cli.uninstall();

  @override
  Future<int> stop({required bool drain, int waitSeconds = 0}) async {
    final conn = connection();
    if (conn == null) return 0;
    try {
      final r = await conn.agentService.stopAgent(
        pb.StopAgentRequest(drain: drain, waitSeconds: waitSeconds),
        options: _options,
      );
      return r.activeRuns;
    } on GrpcError {
      return 0;
    }
  }
}
