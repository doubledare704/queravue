import 'package:queravue/features/connections/domain/cancellation.dart';

import 'dart:async';

import 'package:queravue/core_client/core_connection.dart';
import 'package:queravue/core_client/gen/queravue/v1/assistant.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/compare.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/mcp.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/completion.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/diagram.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/agent.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/connections.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/design.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/document.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/explain.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/gridfs.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/mockdata.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/monitor.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/rbac.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/tasks.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/transfer.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/history.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/index.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/keyvalue.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/query.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/querybuilder.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/schema.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/session.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/shell.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/stats.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/table.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/validation.pbgrpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/workspace.pbgrpc.dart';
import 'package:queravue/core_client/agent_cli.dart';
import 'package:queravue/core_client/agent_descriptor.dart';
import 'package:queravue/core_client/agent_launcher.dart';
import 'package:queravue/core_client/core_launcher.dart';
import 'package:queravue/features/agent/data/agent_repository.dart';
import 'package:queravue/features/agent/domain/agent_models.dart';
import 'package:queravue/features/tasks/data/task_repository.dart';
import 'package:queravue/features/tasks/domain/task_models.dart' as t;

class FakeCoreHandle implements CoreHandle {
  FakeCoreHandle(this.pid);

  @override
  final int pid;
  final _exit = Completer<int>();
  bool killed = false;
  bool shutDown = false;

  @override
  String get socketPath => '/tmp/fake-$pid.sock';

  @override
  String get token => 'token-$pid';

  @override
  Future<int> get exitCode => _exit.future;

  /// Simulates the process dying on its own (e.g. kill -9).
  void die([int code = -9]) {
    if (!_exit.isCompleted) _exit.complete(code);
  }

  @override
  Future<void> kill() async {
    killed = true;
    die();
  }

  @override
  Future<void> shutdown({Duration timeout = const Duration(seconds: 3)}) async {
    shutDown = true;
    die(0);
  }
}

/// Launcher whose next results are scripted: `null` = succeed, else throw.
class FakeCoreLauncher implements CoreLauncher {
  final handles = <FakeCoreHandle>[];
  final failures = <Object?>[];

  @override
  Future<CoreHandle> launch() async {
    if (failures.isNotEmpty) {
      final failure = failures.removeAt(0);
      if (failure != null) throw failure;
    }
    final handle = FakeCoreHandle(1000 + handles.length);
    handles.add(handle);
    return handle;
  }
}

class FakeCoreConnection implements CoreConnection {
  FakeCoreConnection(
    this.handle, {
    this.hangOnClose = false,
    this.version = '0.1.0-dev',
    this.autoBeat = true,
  });

  final FakeCoreHandle handle;
  final String version;
  final bool autoBeat;

  /// Simulates grpc-dart's terminate() hanging after the peer died.
  final bool hangOnClose;
  final health$ = StreamController<HealthResponse>();
  bool closed = false;
  Object? helloError;

  void beat() =>
      health$.add(HealthResponse(status: HealthStatus.HEALTH_STATUS_SERVING));

  @override
  Future<CoreInfo> hello() async {
    if (helloError case final error?) throw error;
    return CoreInfo(
      version: version,
      protocolVersion: 1,
      capabilities: const {'health'},
    );
  }

  @override
  Stream<HealthResponse> health({int intervalMs = 1000}) {
    if (autoBeat) beat();
    // Like gRPC: the stream errors out when the process dies.
    unawaited(
      handle.exitCode.then((_) {
        if (!health$.isClosed) {
          health$.addError(StateError('connection lost'));
          unawaited(health$.close());
        }
      }),
    );
    return health$.stream;
  }

  @override
  ConnectionServiceClient get connectionService =>
      throw UnimplementedError('use a fake ConnectionsRepository');

  @override
  SessionServiceClient get sessionService =>
      throw UnimplementedError('use a fake QueryRepository');

  @override
  QueryServiceClient get queryService =>
      throw UnimplementedError('use a fake QueryRepository');

  @override
  SchemaServiceClient get schemaService =>
      throw UnimplementedError('use a fake SchemaRepository');

  @override
  TableServiceClient get tableService =>
      throw UnimplementedError('use a fake TableRepository');

  @override
  HistoryServiceClient get historyService =>
      throw UnimplementedError('use a fake HistoryRepository');

  @override
  DocumentServiceClient get documentService =>
      throw UnimplementedError('use a fake DocumentRepository');

  @override
  KeyValueServiceClient get keyValueService =>
      throw UnimplementedError('use a fake KeyValueRepository');

  @override
  Stream<ScanKeysResponse> scanKeyValues(ScanKeysRequest request) =>
      throw UnimplementedError('use a fake KeyValueRepository');

  @override
  ShellServiceClient get shellService =>
      throw UnimplementedError('use a fake ShellRepository');

  @override
  WorkspaceServiceClient get workspaceService =>
      throw UnimplementedError('use a fake WorkspaceRepository');

  @override
  IndexServiceClient get indexService =>
      throw UnimplementedError('use a fake AdminRepository');

  @override
  StatsServiceClient get statsService =>
      throw UnimplementedError('use a fake AdminRepository');

  @override
  ValidationServiceClient get validationService =>
      throw UnimplementedError('use a fake AdminRepository');

  @override
  SchemaDesignServiceClient get designService =>
      throw UnimplementedError('use a fake DesignRepository');

  @override
  CompletionServiceClient get completionService =>
      throw UnimplementedError('use a fake CompletionRepository');

  @override
  DiagramServiceClient get diagramService =>
      throw UnimplementedError('use a fake DiagramRepository');

  @override
  QueryBuilderServiceClient get queryBuilderService =>
      throw UnimplementedError('use a fake QueryBuilderRepository');

  @override
  GridFsServiceClient get gridFsService =>
      throw UnimplementedError('use a fake GridFsRepository');

  @override
  TransferServiceClient get transferService =>
      throw UnimplementedError('use a fake transfer repository');

  @override
  MockDataServiceClient get mockDataService =>
      throw UnimplementedError('use a fake mock data repository');

  @override
  ExplainServiceClient get explainService =>
      throw UnimplementedError('use a fake explain repository');

  @override
  MonitorServiceClient get monitorService =>
      throw UnimplementedError('use a fake monitor repository');

  @override
  RbacServiceClient get rbacService =>
      throw UnimplementedError('use a fake rbac repository');

  @override
  TaskServiceClient get taskService =>
      throw UnimplementedError('use a fake task repository');

  @override
  AgentServiceClient get agentService =>
      throw UnimplementedError('use a fake agent repository');

  @override
  CompareServiceClient get compareService =>
      throw UnimplementedError('use a fake compare repository');

  @override
  SyncServiceClient get syncService =>
      throw UnimplementedError('use a fake sync repository');

  @override
  DashboardServiceClient get dashboardService =>
      throw UnimplementedError('use a fake dashboard repository');

  @override
  AssistantServiceClient get assistantService =>
      throw UnimplementedError('use a fake assistant repository');

  @override
  McpServiceClient get mcpService =>
      throw UnimplementedError('use a fake MCP repository');

  @override
  Future<UploadResponse> uploadGridFsFile(
    Stream<UploadRequest> requests,
    CancellationToken cancel,
  ) => throw UnimplementedError();

  @override
  Stream<ImportResponse> importFile(
    Stream<ImportRequest> requests,
    CancellationToken cancel,
  ) => throw UnimplementedError('use a fake transfer repository');

  @override
  Future<void> close() async {
    closed = true;
    if (hangOnClose) return Completer<void>().future;
    if (!health$.isClosed) await health$.close();
  }
}

class FakeAgentRunFiles implements AgentRunFiles {
  AgentDescriptor? descriptor;
  String? token;

  @override
  Future<AgentDescriptor?> readDescriptor() async => descriptor;

  @override
  Future<String?> readToken() async => token;
}

AgentDescriptor fakeAgentDescriptor({
  int pid = 4242,
  int protocolVersion = appProtocolVersion,
  String binaryPath = '/app/queravued',
}) => AgentDescriptor(
  pid: pid,
  socketPath: '/tmp/agent-$pid.sock',
  version: '1.0.0',
  protocolVersion: protocolVersion,
  binaryPath: binaryPath,
  mode: 'agent',
);

class FakeAgentProbe implements AgentProbe {
  final answers = <String, AgentProbeResult>{};
  final probedTokens = <String>[];
  final stops = <bool>[];
  void Function()? onStop;

  @override
  Future<AgentProbeResult?> probe(CoreHandle handle) async {
    probedTokens.add(handle.token);
    return answers[handle.socketPath];
  }

  @override
  Future<void> stop(CoreHandle handle, {required bool drain}) async {
    stops.add(drain);
    answers.remove(handle.socketPath);
    onStop?.call();
  }
}

class FakeAgentCli implements AgentCli {
  AgentInstallStatus installStatus = AgentInstallStatus.notInstalled;
  int starts = 0;
  int installs = 0;
  int uninstalls = 0;
  void Function()? onStart;
  Object? installFailure;
  String? bundledVersion;

  @override
  Future<String?> version() async => bundledVersion;

  @override
  Future<AgentInstallStatus> status() async => installStatus;

  @override
  Future<void> install() async {
    installs++;
    if (installFailure != null) throw installFailure!;
  }

  @override
  Future<void> uninstall() async => uninstalls++;

  @override
  Future<void> start() async {
    starts++;
    onStart?.call();
  }
}

class FakeAgentAttachControl implements AgentAttachControl {
  final _changes = StreamController<AgentSkew?>.broadcast();
  AgentSkew? _skew;
  bool paused = false;
  int cancelCalls = 0;

  void emitSkew(AgentSkew? skew) {
    _skew = skew;
    _changes.add(skew);
  }

  @override
  AgentSkew? get skew => _skew;

  @override
  Stream<AgentSkew?> get skewChanges => _changes.stream;

  @override
  Future<void> cancelRunsAndUpdate() async {
    cancelCalls++;
    emitSkew(null);
  }

  @override
  set agentStartPaused(bool value) => paused = value;
}

class FakeAgentRepository implements AgentRepository {
  AgentInstallStatus install$ = AgentInstallStatus.notInstalled;
  AgentProcessStatus? process$;
  final calls = <String>[];
  int activeRunsOnStop = 0;
  void Function()? onStop;
  Object? installFailure;

  @override
  Future<AgentInstallStatus> installStatus() async => install$;

  @override
  Future<AgentProcessStatus?> processStatus() async => process$;

  @override
  Future<void> install() async {
    calls.add('install');
    if (installFailure != null) throw installFailure!;
    install$ = const AgentInstallStatus(registered: true, running: true);
  }

  @override
  Future<void> uninstall() async {
    calls.add('uninstall');
    install$ = AgentInstallStatus.notInstalled;
  }

  @override
  Future<int> stop({required bool drain, int waitSeconds = 0}) async {
    calls.add('stop(drain: $drain, wait: $waitSeconds)');
    onStop?.call();
    return activeRunsOnStop;
  }
}

class FakeTaskRepository implements TaskRepository {
  final watchers = <StreamController<t.TaskWatchEvent>>[];
  final cancelled = <String>[];

  StreamController<t.TaskWatchEvent> get latest => watchers.last;

  @override
  Stream<t.TaskWatchEvent> watchTasks() {
    final controller = StreamController<t.TaskWatchEvent>();
    watchers.add(controller);
    return controller.stream;
  }

  @override
  Future<t.TaskResult<t.RunPage>> listRuns({
    String jobId = '',
    List<t.RunStatus> statuses = const [],
    int pageSize = 100,
    String pageToken = '',
  }) async => const t.TaskResult.ok(t.RunPage(runs: []));

  @override
  Future<t.TaskResult<t.RunModel>> getRun(String runId) =>
      throw UnimplementedError();

  @override
  Stream<t.RunLogEvent> streamRunLogs(String runId, {int fromSeq = 0}) =>
      const Stream.empty();

  @override
  Future<t.TaskResult<String>> runJobNow(
    String jobId, {
    bool confirmed = false,
  }) async => const t.TaskResult.ok('run-1');

  @override
  Future<t.TaskFailure?> cancelRun(String runId) async {
    cancelled.add(runId);
    return null;
  }

  @override
  Future<t.TaskResult<t.JobModel>> setJobEnabled(
    String jobId, {
    required bool enabled,
    bool confirmed = false,
  }) => throw UnimplementedError();

  @override
  Future<t.TaskFailure?> deleteJob(String jobId) async => null;

  @override
  Future<t.TaskResult<int>> pruneRuns({String jobId = ''}) async =>
      const t.TaskResult.ok(0);
}
