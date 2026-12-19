import 'dart:async';

import 'package:grpc/grpc.dart';

import '../features/connections/domain/cancellation.dart';
import 'core_launcher.dart';
import 'grpc_stream.dart';
import 'gridfs_upload.dart';
import 'gen/queravue/v1/completion.pbgrpc.dart';
import 'gen/queravue/v1/diagram.pbgrpc.dart';
import 'gen/queravue/v1/agent.pbgrpc.dart';
import 'gen/queravue/v1/assistant.pbgrpc.dart';
import 'gen/queravue/v1/mcp.pbgrpc.dart';
import 'gen/queravue/v1/connections.pbgrpc.dart';
import 'gen/queravue/v1/core.pbgrpc.dart';
import 'gen/queravue/v1/dashboard.pbgrpc.dart';
import 'gen/queravue/v1/design.pbgrpc.dart';
import 'gen/queravue/v1/document.pbgrpc.dart';
import 'gen/queravue/v1/explain.pbgrpc.dart';
import 'gen/queravue/v1/gridfs.pbgrpc.dart';
import 'gen/queravue/v1/mockdata.pbgrpc.dart';
import 'gen/queravue/v1/monitor.pbgrpc.dart';
import 'gen/queravue/v1/tasks.pbgrpc.dart';
import 'gen/queravue/v1/transfer.pbgrpc.dart';
import 'gen/queravue/v1/history.pbgrpc.dart';
import 'gen/queravue/v1/index.pbgrpc.dart';
import 'gen/queravue/v1/keyvalue.pbgrpc.dart';
import 'gen/queravue/v1/compare.pbgrpc.dart';
import 'gen/queravue/v1/query.pbgrpc.dart';
import 'gen/queravue/v1/rbac.pbgrpc.dart';
import 'gen/queravue/v1/querybuilder.pbgrpc.dart';
import 'gen/queravue/v1/schema.pbgrpc.dart';
import 'gen/queravue/v1/session.pbgrpc.dart';
import 'gen/queravue/v1/shell.pbgrpc.dart';
import 'gen/queravue/v1/stats.pbgrpc.dart';
import 'gen/queravue/v1/table.pbgrpc.dart';
import 'gen/queravue/v1/validation.pbgrpc.dart';
import 'gen/queravue/v1/workspace.pbgrpc.dart';

export 'gen/queravue/v1/core.pb.dart' show HealthResponse;
export 'gen/queravue/v1/core.pbenum.dart' show HealthStatus;

/// What the core reported in its Hello handshake.
class CoreInfo {
  const CoreInfo({
    required this.version,
    required this.protocolVersion,
    required this.capabilities,
  });

  final String version;
  final int protocolVersion;
  final Set<String> capabilities;
}

/// A client connection to one core process.
abstract interface class CoreConnection {
  /// Performs the Hello handshake.
  Future<CoreInfo> hello();

  /// Streams heartbeats until cancelled or the core goes away.
  Stream<HealthResponse> health({int intervalMs});

  /// Client for saved connections, authenticated with the core's token.
  ConnectionServiceClient get connectionService;

  /// Client for live sessions, authenticated with the core's token.
  SessionServiceClient get sessionService;

  /// Client for running statements and reading results.
  QueryServiceClient get queryService;

  /// Client for database schema introspection.
  SchemaServiceClient get schemaService;

  /// Client for table browsing and inline editing.
  TableServiceClient get tableService;

  /// Client for query execution history.
  HistoryServiceClient get historyService;

  /// Client for browsing and editing documents.
  DocumentServiceClient get documentService;

  /// Client for the Mongo shell.
  ShellServiceClient get shellService;

  KeyValueServiceClient get keyValueService;

  Stream<ScanKeysResponse> scanKeyValues(ScanKeysRequest request);

  /// Client for the workspace of saved queries and scripts.
  WorkspaceServiceClient get workspaceService;

  /// Client for listing, creating and dropping indexes.
  IndexServiceClient get indexService;

  /// Client for table and collection statistics.
  StatsServiceClient get statsService;

  /// Client for Mongo collection validators.
  ValidationServiceClient get validationService;

  /// Client for previewing and applying schema changes.
  SchemaDesignServiceClient get designService;

  /// Client for editor completion and SQL formatting.
  CompletionServiceClient get completionService;

  /// Client for schema diagrams.
  DiagramServiceClient get diagramService;

  /// Client for visual query builders.
  QueryBuilderServiceClient get queryBuilderService;

  /// Client for GridFS buckets.
  GridFsServiceClient get gridFsService;

  TransferServiceClient get transferService;

  MockDataServiceClient get mockDataService;

  ExplainServiceClient get explainService;

  MonitorServiceClient get monitorService;

  RbacServiceClient get rbacService;

  TaskServiceClient get taskService;

  AgentServiceClient get agentService;

  /// Client for schema and data comparison.
  CompareServiceClient get compareService;

  SyncServiceClient get syncService;

  /// Client for loading, saving and running dashboards.
  DashboardServiceClient get dashboardService;

  AssistantServiceClient get assistantService;

  McpServiceClient get mcpService;

  Future<UploadResponse> uploadGridFsFile(
    Stream<UploadRequest> requests,
    CancellationToken cancel,
  );

  Stream<ImportResponse> importFile(
    Stream<ImportRequest> requests,
    CancellationToken cancel,
  );

  /// Closes the underlying channel.
  Future<void> close();
}

/// Opens a [CoreConnection] to a launched core.
typedef CoreConnector = Future<CoreConnection> Function(CoreHandle handle);

/// gRPC implementation over the core's Unix socket.
class GrpcCoreConnection implements CoreConnection {
  GrpcCoreConnection._(
    this._channel,
    this._openChannel,
    this._endpoint,
    this._token,
  ) : _client = CoreServiceClient(_channel),
      _auth = CallOptions(metadata: {'authorization': 'Bearer $_token'}) {
    connectionService = ConnectionServiceClient(_channel, options: _auth);
    sessionService = SessionServiceClient(_channel, options: _auth);
    queryService = QueryServiceClient(_channel, options: _auth);
    schemaService = SchemaServiceClient(_channel, options: _auth);
    tableService = TableServiceClient(_channel, options: _auth);
    historyService = HistoryServiceClient(_channel, options: _auth);
    documentService = DocumentServiceClient(_channel, options: _auth);
    keyValueService = KeyValueServiceClient(_channel, options: _auth);
    shellService = ShellServiceClient(_channel, options: _auth);
    workspaceService = WorkspaceServiceClient(_channel, options: _auth);
    indexService = IndexServiceClient(_channel, options: _auth);
    statsService = StatsServiceClient(_channel, options: _auth);
    validationService = ValidationServiceClient(_channel, options: _auth);
    designService = SchemaDesignServiceClient(_channel, options: _auth);
    completionService = CompletionServiceClient(_channel, options: _auth);
    diagramService = DiagramServiceClient(_channel, options: _auth);
    queryBuilderService = QueryBuilderServiceClient(_channel, options: _auth);
    gridFsService = GridFsServiceClient(_channel, options: _auth);
    transferService = TransferServiceClient(_channel, options: _auth);
    mockDataService = MockDataServiceClient(_channel, options: _auth);
    explainService = ExplainServiceClient(_channel, options: _auth);
    monitorService = MonitorServiceClient(_channel, options: _auth);
    rbacService = RbacServiceClient(_channel, options: _auth);
    taskService = TaskServiceClient(_channel, options: _auth);
    agentService = AgentServiceClient(_channel, options: _auth);
    compareService = CompareServiceClient(_channel, options: _auth);
    syncService = SyncServiceClient(_channel, options: _auth);
    dashboardService = DashboardServiceClient(_channel, options: _auth);
    assistantService = AssistantServiceClient(_channel, options: _auth);
    mcpService = McpServiceClient(_channel, options: _auth);
  }

  /// Connects to [handle]'s socket. The connection is lazy; the first RPC
  /// establishes it.
  static Future<CoreConnection> connect(CoreHandle handle) async {
    final endpoint = CoreEndpoint.parse(handle.socketPath);
    ClientChannel openChannel() => ClientChannel(
      endpoint.address,
      port: endpoint.port,
      options: const ChannelOptions(
        credentials: ChannelCredentials.insecure(),
        // Fail fast instead of retrying a dead socket; the supervisor
        // restarts the core.
        connectionTimeout: Duration(seconds: 2),
      ),
    );
    return GrpcCoreConnection._(
      openChannel(),
      openChannel,
      endpoint,
      handle.token,
    );
  }

  static const _clientVersion = '0.1.0';
  static const _importIdleTimeout = Duration(minutes: 30);

  final ClientChannel _channel;
  final CoreEndpoint _endpoint;
  final String _token;
  final ClientChannel Function() _openChannel;
  final _scanChannels = <ClientChannel>{};
  final CoreServiceClient _client;
  final CallOptions _auth;

  @override
  late final ConnectionServiceClient connectionService;

  @override
  late final SessionServiceClient sessionService;

  @override
  late final QueryServiceClient queryService;

  @override
  late final SchemaServiceClient schemaService;

  @override
  late final TableServiceClient tableService;

  @override
  late final HistoryServiceClient historyService;

  @override
  late final DocumentServiceClient documentService;

  @override
  late final ShellServiceClient shellService;

  @override
  late final KeyValueServiceClient keyValueService;

  @override
  Stream<ScanKeysResponse> scanKeyValues(ScanKeysRequest request) {
    // A paused scan can consume its entire HTTP/2 connection window.
    final channel = _openChannel();
    final output = StreamController<ScanKeysResponse>();
    StreamSubscription<ScanKeysResponse>? subscription;
    final drained = Completer<void>();
    var cancelled = false;
    output.onListen = () {
      _scanChannels.add(channel);
      subscription = KeyValueServiceClient(channel, options: _auth)
          .scanKeys(request)
          .listen(
            (page) {
              if (!cancelled) output.add(page);
            },
            onError: (Object error, StackTrace stack) {
              if (!cancelled) output.addError(error, stack);
            },
            onDone: () {
              drained.complete();
              unawaited(output.close());
            },
          );
    };
    output.onPause = () => subscription?.pause();
    output.onResume = () => subscription?.resume();
    output.onCancel = () async {
      cancelled = true;
      // Let queued trailers pass before resetting an already closed stream.
      subscription?.resume();
      await drained.future.timeout(
        const Duration(milliseconds: 50),
        onTimeout: () {},
      );
      await subscription?.cancel();
      _scanChannels.remove(channel);
      await channel.shutdown();
    };
    return output.stream;
  }

  @override
  late final WorkspaceServiceClient workspaceService;

  @override
  late final IndexServiceClient indexService;

  @override
  late final StatsServiceClient statsService;

  @override
  late final ValidationServiceClient validationService;

  @override
  late final SchemaDesignServiceClient designService;

  @override
  late final CompletionServiceClient completionService;

  @override
  late final DiagramServiceClient diagramService;

  @override
  late final QueryBuilderServiceClient queryBuilderService;

  @override
  late final GridFsServiceClient gridFsService;

  @override
  late final TransferServiceClient transferService;

  @override
  late final MockDataServiceClient mockDataService;

  @override
  late final ExplainServiceClient explainService;

  @override
  late final MonitorServiceClient monitorService;

  @override
  late final RbacServiceClient rbacService;

  @override
  late final TaskServiceClient taskService;

  @override
  late final AgentServiceClient agentService;

  @override
  late final CompareServiceClient compareService;

  @override
  late final SyncServiceClient syncService;

  @override
  late final DashboardServiceClient dashboardService;

  @override
  late final AssistantServiceClient assistantService;

  @override
  late final McpServiceClient mcpService;

  @override
  Future<UploadResponse> uploadGridFsFile(
    Stream<UploadRequest> requests,
    CancellationToken cancel,
  ) => uploadGridFs(
    _endpoint.address,
    _token,
    requests,
    cancel,
    port: _endpoint.port,
  );

  @override
  Stream<ImportResponse> importFile(
    Stream<ImportRequest> requests,
    CancellationToken cancel,
  ) => bidirectionalGrpcCall<ImportRequest, ImportResponse>(
    address: _endpoint.address,
    token: _token,
    path: '/queravue.v1.TransferService/Import',
    requests: requests,
    decode: ImportResponse.fromBuffer,
    cancel: cancel,
    label: 'Import',
    port: _endpoint.port,
    idleTimeout: _importIdleTimeout,
  );

  @override
  Future<CoreInfo> hello() async {
    final resp = await _client.hello(
      HelloRequest(clientVersion: _clientVersion),
      options: _auth.mergedWith(
        CallOptions(timeout: const Duration(seconds: 3)),
      ),
    );
    return CoreInfo(
      version: resp.coreVersion,
      protocolVersion: resp.protocolVersion,
      capabilities: resp.capabilities.toSet(),
    );
  }

  @override
  Stream<HealthResponse> health({int intervalMs = 1000}) =>
      _client.health(HealthRequest(intervalMs: intervalMs), options: _auth);

  @override
  Future<void> close() async {
    await Future.wait([
      _channel.terminate(),
      for (final channel in _scanChannels.toList()) channel.shutdown(),
    ]);
  }
}
