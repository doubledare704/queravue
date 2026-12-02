// This is a generated file - do not edit.
//
// Generated from queravue/v1/agent.proto.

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

@$core.Deprecated('Use serviceManagerStateDescriptor instead')
const ServiceManagerState$json = {
  '1': 'ServiceManagerState',
  '2': [
    {'1': 'SERVICE_MANAGER_STATE_UNSPECIFIED', '2': 0},
    {'1': 'SERVICE_MANAGER_STATE_NOT_REGISTERED', '2': 1},
    {'1': 'SERVICE_MANAGER_STATE_REGISTERED', '2': 2},
    {'1': 'SERVICE_MANAGER_STATE_BINARY_MISSING', '2': 3},
  ],
};

/// Descriptor for `ServiceManagerState`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List serviceManagerStateDescriptor = $convert.base64Decode(
    'ChNTZXJ2aWNlTWFuYWdlclN0YXRlEiUKIVNFUlZJQ0VfTUFOQUdFUl9TVEFURV9VTlNQRUNJRk'
    'lFRBAAEigKJFNFUlZJQ0VfTUFOQUdFUl9TVEFURV9OT1RfUkVHSVNURVJFRBABEiQKIFNFUlZJ'
    'Q0VfTUFOQUdFUl9TVEFURV9SRUdJU1RFUkVEEAISKAokU0VSVklDRV9NQU5BR0VSX1NUQVRFX0'
    'JJTkFSWV9NSVNTSU5HEAM=');

@$core.Deprecated('Use getAgentStatusRequestDescriptor instead')
const GetAgentStatusRequest$json = {
  '1': 'GetAgentStatusRequest',
};

/// Descriptor for `GetAgentStatusRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getAgentStatusRequestDescriptor =
    $convert.base64Decode('ChVHZXRBZ2VudFN0YXR1c1JlcXVlc3Q=');

@$core.Deprecated('Use getAgentStatusResponseDescriptor instead')
const GetAgentStatusResponse$json = {
  '1': 'GetAgentStatusResponse',
  '2': [
    {
      '1': 'run_mode',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.RunMode',
      '10': 'runMode'
    },
    {'1': 'pid', '3': 2, '4': 1, '5': 13, '10': 'pid'},
    {
      '1': 'started_at',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'startedAt'
    },
    {'1': 'core_version', '3': 4, '4': 1, '5': 9, '10': 'coreVersion'},
    {'1': 'protocol_version', '3': 5, '4': 1, '5': 13, '10': 'protocolVersion'},
    {'1': 'instance_id', '3': 6, '4': 1, '5': 9, '10': 'instanceId'},
    {
      '1': 'service_manager_state',
      '3': 7,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.ServiceManagerState',
      '10': 'serviceManagerState'
    },
    {
      '1': 'scheduler_running',
      '3': 8,
      '4': 1,
      '5': 8,
      '10': 'schedulerRunning'
    },
    {'1': 'active_runs', '3': 9, '4': 1, '5': 13, '10': 'activeRuns'},
    {
      '1': 'next_fire_at',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'nextFireAt'
    },
  ],
};

/// Descriptor for `GetAgentStatusResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getAgentStatusResponseDescriptor = $convert.base64Decode(
    'ChZHZXRBZ2VudFN0YXR1c1Jlc3BvbnNlEi8KCHJ1bl9tb2RlGAEgASgOMhQucXVlcmF2dWUudj'
    'EuUnVuTW9kZVIHcnVuTW9kZRIQCgNwaWQYAiABKA1SA3BpZBI5CgpzdGFydGVkX2F0GAMgASgL'
    'MhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIJc3RhcnRlZEF0EiEKDGNvcmVfdmVyc2lvbh'
    'gEIAEoCVILY29yZVZlcnNpb24SKQoQcHJvdG9jb2xfdmVyc2lvbhgFIAEoDVIPcHJvdG9jb2xW'
    'ZXJzaW9uEh8KC2luc3RhbmNlX2lkGAYgASgJUgppbnN0YW5jZUlkElQKFXNlcnZpY2VfbWFuYW'
    'dlcl9zdGF0ZRgHIAEoDjIgLnF1ZXJhdnVlLnYxLlNlcnZpY2VNYW5hZ2VyU3RhdGVSE3NlcnZp'
    'Y2VNYW5hZ2VyU3RhdGUSKwoRc2NoZWR1bGVyX3J1bm5pbmcYCCABKAhSEHNjaGVkdWxlclJ1bm'
    '5pbmcSHwoLYWN0aXZlX3J1bnMYCSABKA1SCmFjdGl2ZVJ1bnMSPAoMbmV4dF9maXJlX2F0GAog'
    'ASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIKbmV4dEZpcmVBdA==');

@$core.Deprecated('Use stopAgentRequestDescriptor instead')
const StopAgentRequest$json = {
  '1': 'StopAgentRequest',
  '2': [
    {'1': 'drain', '3': 1, '4': 1, '5': 8, '10': 'drain'},
    {'1': 'wait_seconds', '3': 2, '4': 1, '5': 13, '10': 'waitSeconds'},
  ],
};

/// Descriptor for `StopAgentRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stopAgentRequestDescriptor = $convert.base64Decode(
    'ChBTdG9wQWdlbnRSZXF1ZXN0EhQKBWRyYWluGAEgASgIUgVkcmFpbhIhCgx3YWl0X3NlY29uZH'
    'MYAiABKA1SC3dhaXRTZWNvbmRz');

@$core.Deprecated('Use stopAgentResponseDescriptor instead')
const StopAgentResponse$json = {
  '1': 'StopAgentResponse',
  '2': [
    {'1': 'active_runs', '3': 1, '4': 1, '5': 13, '10': 'activeRuns'},
  ],
};

/// Descriptor for `StopAgentResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List stopAgentResponseDescriptor = $convert.base64Decode(
    'ChFTdG9wQWdlbnRSZXNwb25zZRIfCgthY3RpdmVfcnVucxgBIAEoDVIKYWN0aXZlUnVucw==');
