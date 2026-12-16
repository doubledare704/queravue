import 'package:flutter/foundation.dart';

@immutable
class McpApprovalRequest {
  const McpApprovalRequest({
    required this.id,
    required this.clientName,
    required this.connectionId,
    required this.connectionName,
    required this.statement,
    required this.classification,
    required this.expiresAt,
  });

  final String id;
  final String clientName;
  final String connectionId;
  final String connectionName;
  final String statement;
  final String classification;
  final DateTime expiresAt;

  Duration remaining(DateTime now) {
    final left = expiresAt.difference(now);
    return left.isNegative ? Duration.zero : left;
  }
}

enum ApprovalOutcome {
  approved('Approved'),
  denied('Denied'),
  timedOut('Timed out'),
  cancelled('Cancelled by the client'),
  revoked('Access was revoked');

  const ApprovalOutcome(this.label);
  final String label;
}

sealed class ApprovalEvent {
  const ApprovalEvent();
}

class ApprovalPending extends ApprovalEvent {
  const ApprovalPending(this.request);
  final McpApprovalRequest request;
}

class ApprovalResolved extends ApprovalEvent {
  const ApprovalResolved(this.id, this.outcome);
  final String id;
  final ApprovalOutcome? outcome;
}

/// One entry of the approval queue: still waiting, or ended elsewhere and
/// kept until the person dismisses it.
@immutable
class ApprovalItem {
  const ApprovalItem(this.request, {this.ended = false, this.outcome});

  final McpApprovalRequest request;
  final bool ended;
  final ApprovalOutcome? outcome;

  ApprovalItem endedWith(ApprovalOutcome? outcome) =>
      ApprovalItem(request, ended: true, outcome: outcome);

  String get endedMessage => switch (outcome) {
    null => 'Someone else decided first.',
    ApprovalOutcome.approved => 'Approved elsewhere.',
    ApprovalOutcome.denied => 'Denied elsewhere.',
    final o => '${o.label}.',
  };
}

@immutable
class McpAuditEntry {
  const McpAuditEntry({
    required this.time,
    required this.clientName,
    required this.tool,
    required this.connectionId,
    required this.classification,
    required this.errorKind,
    required this.rows,
    required this.duration,
    required this.fingerprint,
  });

  final DateTime time;
  final String clientName;
  final String tool;
  final String connectionId;
  final String classification;
  final String? errorKind;
  final int rows;
  final Duration duration;
  final String fingerprint;

  bool get isSuccess => errorKind == null;
}

@immutable
class McpAuditPage {
  const McpAuditPage({required this.entries, required this.nextPageToken});
  final List<McpAuditEntry> entries;
  final String nextPageToken;
}
