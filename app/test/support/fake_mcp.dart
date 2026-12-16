import 'dart:async';

import 'package:queravue/features/mcp/data/mcp_repository.dart';
import 'package:queravue/features/mcp/domain/mcp_approval.dart';

McpApprovalRequest approvalRequest(
  String id, {
  required DateTime expiresAt,
  String statement = 'DELETE FROM orders WHERE id = 7',
  String client = 'claude-code',
}) => McpApprovalRequest(
  id: id,
  clientName: client,
  connectionId: 'rw',
  connectionName: 'Orders (rw)',
  statement: statement,
  classification: 'write',
  expiresAt: expiresAt,
);

class FakeMcpRepository implements McpRepository {
  final watchers = <StreamController<ApprovalEvent>>[];
  final decisions = <(String, bool)>[];
  var applied = true;
  Object? decideError;
  Completer<void>? decideGate;
  final auditPages = <McpAuditPage>[];
  final auditTokens = <String>[];
  Object? auditError;

  StreamController<ApprovalEvent> get watcher => watchers.last;

  @override
  Stream<ApprovalEvent> watchApprovals() {
    final c = StreamController<ApprovalEvent>();
    watchers.add(c);
    return c.stream;
  }

  @override
  Future<bool> decide(String id, {required bool approve}) async {
    decisions.add((id, approve));
    await decideGate?.future;
    if (decideError case final e?) throw e;
    return applied;
  }

  @override
  Future<McpAuditPage> listAudit({
    String connectionId = '',
    int limit = 100,
    String pageToken = '',
  }) async {
    auditTokens.add(pageToken);
    if (auditError case final e?) {
      auditError = null;
      throw e;
    }
    return auditPages.removeAt(0);
  }
}
