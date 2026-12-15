// This is a generated file - do not edit.
//
// Generated from queravue/v1/mcp.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// McpErrorKind classifies a refused or failed MCP tool call.
class McpErrorKind extends $pb.ProtobufEnum {
  /// Unclassified failure.
  static const McpErrorKind MCP_ERROR_KIND_UNSPECIFIED =
      McpErrorKind._(0, _omitEnumNames ? '' : 'MCP_ERROR_KIND_UNSPECIFIED');

  /// The connection is flagged production.
  static const McpErrorKind MCP_ERROR_KIND_PRODUCTION_REFUSED = McpErrorKind._(
      1, _omitEnumNames ? '' : 'MCP_ERROR_KIND_PRODUCTION_REFUSED');

  /// The connection's mcp_access does not allow the tool.
  static const McpErrorKind MCP_ERROR_KIND_ACCESS_DENIED =
      McpErrorKind._(2, _omitEnumNames ? '' : 'MCP_ERROR_KIND_ACCESS_DENIED');

  /// The statement is not provably a single read.
  static const McpErrorKind MCP_ERROR_KIND_NOT_READ_ONLY =
      McpErrorKind._(3, _omitEnumNames ? '' : 'MCP_ERROR_KIND_NOT_READ_ONLY');

  /// No app is attached to approve the write.
  static const McpErrorKind MCP_ERROR_KIND_NO_APPROVER =
      McpErrorKind._(4, _omitEnumNames ? '' : 'MCP_ERROR_KIND_NO_APPROVER');

  /// A person denied the write.
  static const McpErrorKind MCP_ERROR_KIND_DENIED =
      McpErrorKind._(5, _omitEnumNames ? '' : 'MCP_ERROR_KIND_DENIED');

  /// The approval or the statement timed out.
  static const McpErrorKind MCP_ERROR_KIND_TIMEOUT =
      McpErrorKind._(6, _omitEnumNames ? '' : 'MCP_ERROR_KIND_TIMEOUT');

  /// The connection id does not exist or is not served.
  static const McpErrorKind MCP_ERROR_KIND_CONNECTION_NOT_FOUND =
      McpErrorKind._(
          7, _omitEnumNames ? '' : 'MCP_ERROR_KIND_CONNECTION_NOT_FOUND');

  /// The engine cannot enforce or verify read-only access.
  static const McpErrorKind MCP_ERROR_KIND_READ_ONLY_UNAVAILABLE =
      McpErrorKind._(
          8, _omitEnumNames ? '' : 'MCP_ERROR_KIND_READ_ONLY_UNAVAILABLE');

  /// The database rejected the statement.
  static const McpErrorKind MCP_ERROR_KIND_QUERY_FAILED =
      McpErrorKind._(9, _omitEnumNames ? '' : 'MCP_ERROR_KIND_QUERY_FAILED');

  /// The arguments break the tool's schema.
  static const McpErrorKind MCP_ERROR_KIND_INVALID_ARGUMENTS = McpErrorKind._(
      10, _omitEnumNames ? '' : 'MCP_ERROR_KIND_INVALID_ARGUMENTS');

  /// mcp_access was set to OFF while the call was in flight.
  static const McpErrorKind MCP_ERROR_KIND_REVOKED =
      McpErrorKind._(11, _omitEnumNames ? '' : 'MCP_ERROR_KIND_REVOKED');

  static const $core.List<McpErrorKind> values = <McpErrorKind>[
    MCP_ERROR_KIND_UNSPECIFIED,
    MCP_ERROR_KIND_PRODUCTION_REFUSED,
    MCP_ERROR_KIND_ACCESS_DENIED,
    MCP_ERROR_KIND_NOT_READ_ONLY,
    MCP_ERROR_KIND_NO_APPROVER,
    MCP_ERROR_KIND_DENIED,
    MCP_ERROR_KIND_TIMEOUT,
    MCP_ERROR_KIND_CONNECTION_NOT_FOUND,
    MCP_ERROR_KIND_READ_ONLY_UNAVAILABLE,
    MCP_ERROR_KIND_QUERY_FAILED,
    MCP_ERROR_KIND_INVALID_ARGUMENTS,
    MCP_ERROR_KIND_REVOKED,
  ];

  static final $core.List<McpErrorKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 11);
  static McpErrorKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const McpErrorKind._(super.value, super.name);
}

/// ApprovalOutcome is how a pending approval ended.
class ApprovalOutcome extends $pb.ProtobufEnum {
  /// Not set.
  static const ApprovalOutcome APPROVAL_OUTCOME_UNSPECIFIED = ApprovalOutcome._(
      0, _omitEnumNames ? '' : 'APPROVAL_OUTCOME_UNSPECIFIED');

  /// A person approved; the statement runs.
  static const ApprovalOutcome APPROVAL_OUTCOME_APPROVED =
      ApprovalOutcome._(1, _omitEnumNames ? '' : 'APPROVAL_OUTCOME_APPROVED');

  /// A person denied.
  static const ApprovalOutcome APPROVAL_OUTCOME_DENIED =
      ApprovalOutcome._(2, _omitEnumNames ? '' : 'APPROVAL_OUTCOME_DENIED');

  /// Nobody decided before expires_at.
  static const ApprovalOutcome APPROVAL_OUTCOME_TIMED_OUT =
      ApprovalOutcome._(3, _omitEnumNames ? '' : 'APPROVAL_OUTCOME_TIMED_OUT');

  /// The client cancelled or its session ended.
  static const ApprovalOutcome APPROVAL_OUTCOME_CANCELLED =
      ApprovalOutcome._(4, _omitEnumNames ? '' : 'APPROVAL_OUTCOME_CANCELLED');

  /// mcp_access was set to OFF or the connection became production.
  static const ApprovalOutcome APPROVAL_OUTCOME_REVOKED =
      ApprovalOutcome._(5, _omitEnumNames ? '' : 'APPROVAL_OUTCOME_REVOKED');

  static const $core.List<ApprovalOutcome> values = <ApprovalOutcome>[
    APPROVAL_OUTCOME_UNSPECIFIED,
    APPROVAL_OUTCOME_APPROVED,
    APPROVAL_OUTCOME_DENIED,
    APPROVAL_OUTCOME_TIMED_OUT,
    APPROVAL_OUTCOME_CANCELLED,
    APPROVAL_OUTCOME_REVOKED,
  ];

  static final $core.List<ApprovalOutcome?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static ApprovalOutcome? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ApprovalOutcome._(super.value, super.name);
}

/// ApprovalDecision is a person's answer.
class ApprovalDecision extends $pb.ProtobufEnum {
  /// Not set; rejected.
  static const ApprovalDecision APPROVAL_DECISION_UNSPECIFIED =
      ApprovalDecision._(
          0, _omitEnumNames ? '' : 'APPROVAL_DECISION_UNSPECIFIED');

  /// Run the statement.
  static const ApprovalDecision APPROVAL_DECISION_APPROVE =
      ApprovalDecision._(1, _omitEnumNames ? '' : 'APPROVAL_DECISION_APPROVE');

  /// Refuse the statement.
  static const ApprovalDecision APPROVAL_DECISION_DENY =
      ApprovalDecision._(2, _omitEnumNames ? '' : 'APPROVAL_DECISION_DENY');

  static const $core.List<ApprovalDecision> values = <ApprovalDecision>[
    APPROVAL_DECISION_UNSPECIFIED,
    APPROVAL_DECISION_APPROVE,
    APPROVAL_DECISION_DENY,
  ];

  static final $core.List<ApprovalDecision?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static ApprovalDecision? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ApprovalDecision._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
