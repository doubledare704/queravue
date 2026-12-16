import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/mcp.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/mcp.pbenum.dart' as pbe;
import '../domain/mcp_approval.dart';

abstract interface class McpRepository {
  /// Core sends every pending approval first, then live events. The stream
  /// ends or errors when core drops the watcher.
  Stream<ApprovalEvent> watchApprovals();

  /// False when another decision won or the approval already ended.
  Future<bool> decide(String id, {required bool approve});

  Future<McpAuditPage> listAudit({
    String connectionId = '',
    int limit = 100,
    String pageToken = '',
  });
}

final mcpRepositoryProvider = Provider<McpRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcMcpRepository(() => supervisor.connection);
});

class GrpcMcpRepository implements McpRepository {
  GrpcMcpRepository(this._connection);

  final CoreConnection? Function() _connection;

  static final _options = CallOptions(timeout: const Duration(seconds: 15));

  CoreConnection get _conn {
    final c = _connection();
    if (c == null) throw StateError('Core is not connected');
    return c;
  }

  @override
  Stream<ApprovalEvent> watchApprovals() => _conn.mcpService
      .watchApprovals(pb.WatchApprovalsRequest())
      .map(_eventOf)
      .where((e) => e != null)
      .cast<ApprovalEvent>();

  @override
  Future<bool> decide(String id, {required bool approve}) async {
    final r = await _conn.mcpService.decideApproval(
      pb.DecideApprovalRequest(
        id: id,
        decision: approve
            ? pbe.ApprovalDecision.APPROVAL_DECISION_APPROVE
            : pbe.ApprovalDecision.APPROVAL_DECISION_DENY,
      ),
      options: _options,
    );
    return r.applied;
  }

  @override
  Future<McpAuditPage> listAudit({
    String connectionId = '',
    int limit = 100,
    String pageToken = '',
  }) async {
    final r = await _conn.mcpService.listAudit(
      pb.ListAuditRequest(
        connectionId: connectionId,
        limit: limit,
        pageToken: pageToken,
      ),
      options: _options,
    );
    return McpAuditPage(
      entries: [for (final e in r.entries) _auditOf(e)],
      nextPageToken: r.nextPageToken,
    );
  }
}

ApprovalEvent? _eventOf(pb.WatchApprovalsResponse r) => switch (r
    .whichEvent()) {
  pb.WatchApprovalsResponse_Event.pending => ApprovalPending(
    McpApprovalRequest(
      id: r.pending.id,
      clientName: r.pending.clientName,
      connectionId: r.pending.connectionId,
      connectionName: r.pending.connectionName,
      statement: r.pending.statement,
      classification: r.pending.classification,
      expiresAt: r.pending.expiresAt.toDateTime(),
    ),
  ),
  pb.WatchApprovalsResponse_Event.resolved => ApprovalResolved(
    r.resolved.id,
    switch (r.resolved.outcome) {
      pbe.ApprovalOutcome.APPROVAL_OUTCOME_APPROVED => ApprovalOutcome.approved,
      pbe.ApprovalOutcome.APPROVAL_OUTCOME_DENIED => ApprovalOutcome.denied,
      pbe.ApprovalOutcome.APPROVAL_OUTCOME_TIMED_OUT =>
        ApprovalOutcome.timedOut,
      pbe.ApprovalOutcome.APPROVAL_OUTCOME_CANCELLED =>
        ApprovalOutcome.cancelled,
      pbe.ApprovalOutcome.APPROVAL_OUTCOME_REVOKED => ApprovalOutcome.revoked,
      _ => null,
    },
  ),
  pb.WatchApprovalsResponse_Event.notSet => null,
};

McpAuditEntry _auditOf(pb.McpAuditEntry e) => McpAuditEntry(
  time: e.time.toDateTime(),
  clientName: e.clientName,
  tool: e.tool,
  connectionId: e.connectionId,
  classification: e.classification,
  errorKind: e.errorKind == pbe.McpErrorKind.MCP_ERROR_KIND_UNSPECIFIED
      ? null
      : _errorLabel(e.errorKind),
  rows: e.rows.toInt(),
  duration: Duration(
    microseconds:
        e.duration.seconds.toInt() * 1000000 + e.duration.nanos ~/ 1000,
  ),
  fingerprint: e.statementFingerprint,
);

String _errorLabel(pbe.McpErrorKind k) =>
    k.name.replaceFirst('MCP_ERROR_KIND_', '');
