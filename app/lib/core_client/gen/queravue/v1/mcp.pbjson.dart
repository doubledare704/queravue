// This is a generated file - do not edit.
//
// Generated from queravue/v1/mcp.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports
// ignore_for_file: unused_import

import 'dart:convert' as $convert;
import 'dart:core' as $core;
import 'dart:typed_data' as $typed_data;

@$core.Deprecated('Use mcpErrorKindDescriptor instead')
const McpErrorKind$json = {
  '1': 'McpErrorKind',
  '2': [
    {'1': 'MCP_ERROR_KIND_UNSPECIFIED', '2': 0},
    {'1': 'MCP_ERROR_KIND_PRODUCTION_REFUSED', '2': 1},
    {'1': 'MCP_ERROR_KIND_ACCESS_DENIED', '2': 2},
    {'1': 'MCP_ERROR_KIND_NOT_READ_ONLY', '2': 3},
    {'1': 'MCP_ERROR_KIND_NO_APPROVER', '2': 4},
    {'1': 'MCP_ERROR_KIND_DENIED', '2': 5},
    {'1': 'MCP_ERROR_KIND_TIMEOUT', '2': 6},
    {'1': 'MCP_ERROR_KIND_CONNECTION_NOT_FOUND', '2': 7},
    {'1': 'MCP_ERROR_KIND_READ_ONLY_UNAVAILABLE', '2': 8},
    {'1': 'MCP_ERROR_KIND_QUERY_FAILED', '2': 9},
    {'1': 'MCP_ERROR_KIND_INVALID_ARGUMENTS', '2': 10},
    {'1': 'MCP_ERROR_KIND_REVOKED', '2': 11},
  ],
};

/// Descriptor for `McpErrorKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List mcpErrorKindDescriptor = $convert.base64Decode(
    'CgxNY3BFcnJvcktpbmQSHgoaTUNQX0VSUk9SX0tJTkRfVU5TUEVDSUZJRUQQABIlCiFNQ1BfRV'
    'JST1JfS0lORF9QUk9EVUNUSU9OX1JFRlVTRUQQARIgChxNQ1BfRVJST1JfS0lORF9BQ0NFU1Nf'
    'REVOSUVEEAISIAocTUNQX0VSUk9SX0tJTkRfTk9UX1JFQURfT05MWRADEh4KGk1DUF9FUlJPUl'
    '9LSU5EX05PX0FQUFJPVkVSEAQSGQoVTUNQX0VSUk9SX0tJTkRfREVOSUVEEAUSGgoWTUNQX0VS'
    'Uk9SX0tJTkRfVElNRU9VVBAGEicKI01DUF9FUlJPUl9LSU5EX0NPTk5FQ1RJT05fTk9UX0ZPVU'
    '5EEAcSKAokTUNQX0VSUk9SX0tJTkRfUkVBRF9PTkxZX1VOQVZBSUxBQkxFEAgSHwobTUNQX0VS'
    'Uk9SX0tJTkRfUVVFUllfRkFJTEVEEAkSJAogTUNQX0VSUk9SX0tJTkRfSU5WQUxJRF9BUkdVTU'
    'VOVFMQChIaChZNQ1BfRVJST1JfS0lORF9SRVZPS0VEEAs=');

@$core.Deprecated('Use approvalOutcomeDescriptor instead')
const ApprovalOutcome$json = {
  '1': 'ApprovalOutcome',
  '2': [
    {'1': 'APPROVAL_OUTCOME_UNSPECIFIED', '2': 0},
    {'1': 'APPROVAL_OUTCOME_APPROVED', '2': 1},
    {'1': 'APPROVAL_OUTCOME_DENIED', '2': 2},
    {'1': 'APPROVAL_OUTCOME_TIMED_OUT', '2': 3},
    {'1': 'APPROVAL_OUTCOME_CANCELLED', '2': 4},
    {'1': 'APPROVAL_OUTCOME_REVOKED', '2': 5},
  ],
};

/// Descriptor for `ApprovalOutcome`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List approvalOutcomeDescriptor = $convert.base64Decode(
    'Cg9BcHByb3ZhbE91dGNvbWUSIAocQVBQUk9WQUxfT1VUQ09NRV9VTlNQRUNJRklFRBAAEh0KGU'
    'FQUFJPVkFMX09VVENPTUVfQVBQUk9WRUQQARIbChdBUFBST1ZBTF9PVVRDT01FX0RFTklFRBAC'
    'Eh4KGkFQUFJPVkFMX09VVENPTUVfVElNRURfT1VUEAMSHgoaQVBQUk9WQUxfT1VUQ09NRV9DQU'
    '5DRUxMRUQQBBIcChhBUFBST1ZBTF9PVVRDT01FX1JFVk9LRUQQBQ==');

@$core.Deprecated('Use approvalDecisionDescriptor instead')
const ApprovalDecision$json = {
  '1': 'ApprovalDecision',
  '2': [
    {'1': 'APPROVAL_DECISION_UNSPECIFIED', '2': 0},
    {'1': 'APPROVAL_DECISION_APPROVE', '2': 1},
    {'1': 'APPROVAL_DECISION_DENY', '2': 2},
  ],
};

/// Descriptor for `ApprovalDecision`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List approvalDecisionDescriptor = $convert.base64Decode(
    'ChBBcHByb3ZhbERlY2lzaW9uEiEKHUFQUFJPVkFMX0RFQ0lTSU9OX1VOU1BFQ0lGSUVEEAASHQ'
    'oZQVBQUk9WQUxfREVDSVNJT05fQVBQUk9WRRABEhoKFkFQUFJPVkFMX0RFQ0lTSU9OX0RFTlkQ'
    'Ag==');

@$core.Deprecated('Use sessionRequestDescriptor instead')
const SessionRequest$json = {
  '1': 'SessionRequest',
  '2': [
    {'1': 'json_rpc', '3': 1, '4': 1, '5': 12, '10': 'jsonRpc'},
  ],
};

/// Descriptor for `SessionRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List sessionRequestDescriptor = $convert.base64Decode(
    'Cg5TZXNzaW9uUmVxdWVzdBIZCghqc29uX3JwYxgBIAEoDFIHanNvblJwYw==');

@$core.Deprecated('Use sessionResponseDescriptor instead')
const SessionResponse$json = {
  '1': 'SessionResponse',
  '2': [
    {'1': 'json_rpc', '3': 1, '4': 1, '5': 12, '10': 'jsonRpc'},
  ],
};

/// Descriptor for `SessionResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List sessionResponseDescriptor = $convert.base64Decode(
    'Cg9TZXNzaW9uUmVzcG9uc2USGQoIanNvbl9ycGMYASABKAxSB2pzb25ScGM=');

@$core.Deprecated('Use watchApprovalsRequestDescriptor instead')
const WatchApprovalsRequest$json = {
  '1': 'WatchApprovalsRequest',
};

/// Descriptor for `WatchApprovalsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List watchApprovalsRequestDescriptor =
    $convert.base64Decode('ChVXYXRjaEFwcHJvdmFsc1JlcXVlc3Q=');

@$core.Deprecated('Use mcpApprovalDescriptor instead')
const McpApproval$json = {
  '1': 'McpApproval',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'client_name', '3': 2, '4': 1, '5': 9, '10': 'clientName'},
    {'1': 'connection_id', '3': 3, '4': 1, '5': 9, '10': 'connectionId'},
    {'1': 'connection_name', '3': 4, '4': 1, '5': 9, '10': 'connectionName'},
    {'1': 'statement', '3': 5, '4': 1, '5': 9, '10': 'statement'},
    {'1': 'classification', '3': 6, '4': 1, '5': 9, '10': 'classification'},
    {
      '1': 'created_at',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'expires_at',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'expiresAt'
    },
  ],
};

/// Descriptor for `McpApproval`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mcpApprovalDescriptor = $convert.base64Decode(
    'CgtNY3BBcHByb3ZhbBIOCgJpZBgBIAEoCVICaWQSHwoLY2xpZW50X25hbWUYAiABKAlSCmNsaW'
    'VudE5hbWUSIwoNY29ubmVjdGlvbl9pZBgDIAEoCVIMY29ubmVjdGlvbklkEicKD2Nvbm5lY3Rp'
    'b25fbmFtZRgEIAEoCVIOY29ubmVjdGlvbk5hbWUSHAoJc3RhdGVtZW50GAUgASgJUglzdGF0ZW'
    '1lbnQSJgoOY2xhc3NpZmljYXRpb24YBiABKAlSDmNsYXNzaWZpY2F0aW9uEjkKCmNyZWF0ZWRf'
    'YXQYByABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgljcmVhdGVkQXQSOQoKZXhwaX'
    'Jlc19hdBgIIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSCWV4cGlyZXNBdA==');

@$core.Deprecated('Use approvalResolvedDescriptor instead')
const ApprovalResolved$json = {
  '1': 'ApprovalResolved',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'outcome',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.ApprovalOutcome',
      '10': 'outcome'
    },
  ],
};

/// Descriptor for `ApprovalResolved`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List approvalResolvedDescriptor = $convert.base64Decode(
    'ChBBcHByb3ZhbFJlc29sdmVkEg4KAmlkGAEgASgJUgJpZBI2CgdvdXRjb21lGAIgASgOMhwucX'
    'VlcmF2dWUudjEuQXBwcm92YWxPdXRjb21lUgdvdXRjb21l');

@$core.Deprecated('Use watchApprovalsResponseDescriptor instead')
const WatchApprovalsResponse$json = {
  '1': 'WatchApprovalsResponse',
  '2': [
    {
      '1': 'pending',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.McpApproval',
      '9': 0,
      '10': 'pending'
    },
    {
      '1': 'resolved',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ApprovalResolved',
      '9': 0,
      '10': 'resolved'
    },
  ],
  '8': [
    {'1': 'event'},
  ],
};

/// Descriptor for `WatchApprovalsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List watchApprovalsResponseDescriptor = $convert.base64Decode(
    'ChZXYXRjaEFwcHJvdmFsc1Jlc3BvbnNlEjQKB3BlbmRpbmcYASABKAsyGC5xdWVyYXZ1ZS52MS'
    '5NY3BBcHByb3ZhbEgAUgdwZW5kaW5nEjsKCHJlc29sdmVkGAIgASgLMh0ucXVlcmF2dWUudjEu'
    'QXBwcm92YWxSZXNvbHZlZEgAUghyZXNvbHZlZEIHCgVldmVudA==');

@$core.Deprecated('Use decideApprovalRequestDescriptor instead')
const DecideApprovalRequest$json = {
  '1': 'DecideApprovalRequest',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'decision',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.ApprovalDecision',
      '10': 'decision'
    },
  ],
};

/// Descriptor for `DecideApprovalRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List decideApprovalRequestDescriptor = $convert.base64Decode(
    'ChVEZWNpZGVBcHByb3ZhbFJlcXVlc3QSDgoCaWQYASABKAlSAmlkEjkKCGRlY2lzaW9uGAIgAS'
    'gOMh0ucXVlcmF2dWUudjEuQXBwcm92YWxEZWNpc2lvblIIZGVjaXNpb24=');

@$core.Deprecated('Use decideApprovalResponseDescriptor instead')
const DecideApprovalResponse$json = {
  '1': 'DecideApprovalResponse',
  '2': [
    {'1': 'applied', '3': 1, '4': 1, '5': 8, '10': 'applied'},
  ],
};

/// Descriptor for `DecideApprovalResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List decideApprovalResponseDescriptor =
    $convert.base64Decode(
        'ChZEZWNpZGVBcHByb3ZhbFJlc3BvbnNlEhgKB2FwcGxpZWQYASABKAhSB2FwcGxpZWQ=');

@$core.Deprecated('Use listAuditRequestDescriptor instead')
const ListAuditRequest$json = {
  '1': 'ListAuditRequest',
  '2': [
    {'1': 'connection_id', '3': 1, '4': 1, '5': 9, '10': 'connectionId'},
    {'1': 'limit', '3': 2, '4': 1, '5': 13, '10': 'limit'},
    {'1': 'page_token', '3': 3, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListAuditRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listAuditRequestDescriptor = $convert.base64Decode(
    'ChBMaXN0QXVkaXRSZXF1ZXN0EiMKDWNvbm5lY3Rpb25faWQYASABKAlSDGNvbm5lY3Rpb25JZB'
    'IUCgVsaW1pdBgCIAEoDVIFbGltaXQSHQoKcGFnZV90b2tlbhgDIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use mcpAuditEntryDescriptor instead')
const McpAuditEntry$json = {
  '1': 'McpAuditEntry',
  '2': [
    {
      '1': 'time',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'time'
    },
    {'1': 'client_name', '3': 2, '4': 1, '5': 9, '10': 'clientName'},
    {'1': 'tool', '3': 3, '4': 1, '5': 9, '10': 'tool'},
    {'1': 'connection_id', '3': 4, '4': 1, '5': 9, '10': 'connectionId'},
    {'1': 'classification', '3': 5, '4': 1, '5': 9, '10': 'classification'},
    {
      '1': 'error_kind',
      '3': 6,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.McpErrorKind',
      '10': 'errorKind'
    },
    {'1': 'rows', '3': 7, '4': 1, '5': 4, '10': 'rows'},
    {
      '1': 'duration',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Duration',
      '10': 'duration'
    },
    {
      '1': 'statement_fingerprint',
      '3': 9,
      '4': 1,
      '5': 9,
      '10': 'statementFingerprint'
    },
  ],
};

/// Descriptor for `McpAuditEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mcpAuditEntryDescriptor = $convert.base64Decode(
    'Cg1NY3BBdWRpdEVudHJ5Ei4KBHRpbWUYASABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW'
    '1wUgR0aW1lEh8KC2NsaWVudF9uYW1lGAIgASgJUgpjbGllbnROYW1lEhIKBHRvb2wYAyABKAlS'
    'BHRvb2wSIwoNY29ubmVjdGlvbl9pZBgEIAEoCVIMY29ubmVjdGlvbklkEiYKDmNsYXNzaWZpY2'
    'F0aW9uGAUgASgJUg5jbGFzc2lmaWNhdGlvbhI4CgplcnJvcl9raW5kGAYgASgOMhkucXVlcmF2'
    'dWUudjEuTWNwRXJyb3JLaW5kUgllcnJvcktpbmQSEgoEcm93cxgHIAEoBFIEcm93cxI1CghkdX'
    'JhdGlvbhgIIAEoCzIZLmdvb2dsZS5wcm90b2J1Zi5EdXJhdGlvblIIZHVyYXRpb24SMwoVc3Rh'
    'dGVtZW50X2ZpbmdlcnByaW50GAkgASgJUhRzdGF0ZW1lbnRGaW5nZXJwcmludA==');

@$core.Deprecated('Use listAuditResponseDescriptor instead')
const ListAuditResponse$json = {
  '1': 'ListAuditResponse',
  '2': [
    {
      '1': 'entries',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.McpAuditEntry',
      '10': 'entries'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListAuditResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listAuditResponseDescriptor = $convert.base64Decode(
    'ChFMaXN0QXVkaXRSZXNwb25zZRI0CgdlbnRyaWVzGAEgAygLMhoucXVlcmF2dWUudjEuTWNwQX'
    'VkaXRFbnRyeVIHZW50cmllcxImCg9uZXh0X3BhZ2VfdG9rZW4YAiABKAlSDW5leHRQYWdlVG9r'
    'ZW4=');
