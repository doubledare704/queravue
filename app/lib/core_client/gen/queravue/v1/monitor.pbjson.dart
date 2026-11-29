// This is a generated file - do not edit.
//
// Generated from queravue/v1/monitor.proto.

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

@$core.Deprecated('Use monitorErrorKindDescriptor instead')
const MonitorErrorKind$json = {
  '1': 'MonitorErrorKind',
  '2': [
    {'1': 'MONITOR_ERROR_KIND_UNSPECIFIED', '2': 0},
    {'1': 'MONITOR_ERROR_KIND_CONFIRMATION_REQUIRED', '2': 1},
    {'1': 'MONITOR_ERROR_KIND_UNSUPPORTED', '2': 2},
    {'1': 'MONITOR_ERROR_KIND_UNAVAILABLE', '2': 3},
    {'1': 'MONITOR_ERROR_KIND_PERMISSION', '2': 4},
    {'1': 'MONITOR_ERROR_KIND_NETWORK', '2': 5},
    {'1': 'MONITOR_ERROR_KIND_TIMEOUT', '2': 6},
    {'1': 'MONITOR_ERROR_KIND_CANCELED', '2': 7},
    {'1': 'MONITOR_ERROR_KIND_SERVER', '2': 8},
  ],
};

/// Descriptor for `MonitorErrorKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List monitorErrorKindDescriptor = $convert.base64Decode(
    'ChBNb25pdG9yRXJyb3JLaW5kEiIKHk1PTklUT1JfRVJST1JfS0lORF9VTlNQRUNJRklFRBAAEi'
    'wKKE1PTklUT1JfRVJST1JfS0lORF9DT05GSVJNQVRJT05fUkVRVUlSRUQQARIiCh5NT05JVE9S'
    'X0VSUk9SX0tJTkRfVU5TVVBQT1JURUQQAhIiCh5NT05JVE9SX0VSUk9SX0tJTkRfVU5BVkFJTE'
    'FCTEUQAxIhCh1NT05JVE9SX0VSUk9SX0tJTkRfUEVSTUlTU0lPThAEEh4KGk1PTklUT1JfRVJS'
    'T1JfS0lORF9ORVRXT1JLEAUSHgoaTU9OSVRPUl9FUlJPUl9LSU5EX1RJTUVPVVQQBhIfChtNT0'
    '5JVE9SX0VSUk9SX0tJTkRfQ0FOQ0VMRUQQBxIdChlNT05JVE9SX0VSUk9SX0tJTkRfU0VSVkVS'
    'EAg=');

@$core.Deprecated('Use metricUnitDescriptor instead')
const MetricUnit$json = {
  '1': 'MetricUnit',
  '2': [
    {'1': 'METRIC_UNIT_UNSPECIFIED', '2': 0},
    {'1': 'METRIC_UNIT_COUNT', '2': 1},
    {'1': 'METRIC_UNIT_PER_SECOND', '2': 2},
    {'1': 'METRIC_UNIT_BYTES', '2': 3},
    {'1': 'METRIC_UNIT_PERCENT', '2': 4},
    {'1': 'METRIC_UNIT_MILLISECONDS', '2': 5},
    {'1': 'METRIC_UNIT_SECONDS', '2': 6},
  ],
};

/// Descriptor for `MetricUnit`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List metricUnitDescriptor = $convert.base64Decode(
    'CgpNZXRyaWNVbml0EhsKF01FVFJJQ19VTklUX1VOU1BFQ0lGSUVEEAASFQoRTUVUUklDX1VOSV'
    'RfQ09VTlQQARIaChZNRVRSSUNfVU5JVF9QRVJfU0VDT05EEAISFQoRTUVUUklDX1VOSVRfQllU'
    'RVMQAxIXChNNRVRSSUNfVU5JVF9QRVJDRU5UEAQSHAoYTUVUUklDX1VOSVRfTUlMTElTRUNPTk'
    'RTEAUSFwoTTUVUUklDX1VOSVRfU0VDT05EUxAG');

@$core.Deprecated('Use metricKindDescriptor instead')
const MetricKind$json = {
  '1': 'MetricKind',
  '2': [
    {'1': 'METRIC_KIND_UNSPECIFIED', '2': 0},
    {'1': 'METRIC_KIND_GAUGE', '2': 1},
    {'1': 'METRIC_KIND_COUNTER', '2': 2},
  ],
};

/// Descriptor for `MetricKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List metricKindDescriptor = $convert.base64Decode(
    'CgpNZXRyaWNLaW5kEhsKF01FVFJJQ19LSU5EX1VOU1BFQ0lGSUVEEAASFQoRTUVUUklDX0tJTk'
    'RfR0FVR0UQARIXChNNRVRSSUNfS0lORF9DT1VOVEVSEAI=');

@$core.Deprecated('Use metricGroupDescriptor instead')
const MetricGroup$json = {
  '1': 'MetricGroup',
  '2': [
    {'1': 'METRIC_GROUP_UNSPECIFIED', '2': 0},
    {'1': 'METRIC_GROUP_CONNECTIONS', '2': 1},
    {'1': 'METRIC_GROUP_THROUGHPUT', '2': 2},
    {'1': 'METRIC_GROUP_CACHE', '2': 3},
    {'1': 'METRIC_GROUP_MEMORY', '2': 4},
    {'1': 'METRIC_GROUP_REPLICATION', '2': 5},
    {'1': 'METRIC_GROUP_STORAGE', '2': 6},
    {'1': 'METRIC_GROUP_LOCKS', '2': 7},
    {'1': 'METRIC_GROUP_OTHER', '2': 8},
  ],
};

/// Descriptor for `MetricGroup`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List metricGroupDescriptor = $convert.base64Decode(
    'CgtNZXRyaWNHcm91cBIcChhNRVRSSUNfR1JPVVBfVU5TUEVDSUZJRUQQABIcChhNRVRSSUNfR1'
    'JPVVBfQ09OTkVDVElPTlMQARIbChdNRVRSSUNfR1JPVVBfVEhST1VHSFBVVBACEhYKEk1FVFJJ'
    'Q19HUk9VUF9DQUNIRRADEhcKE01FVFJJQ19HUk9VUF9NRU1PUlkQBBIcChhNRVRSSUNfR1JPVV'
    'BfUkVQTElDQVRJT04QBRIYChRNRVRSSUNfR1JPVVBfU1RPUkFHRRAGEhYKEk1FVFJJQ19HUk9V'
    'UF9MT0NLUxAHEhYKEk1FVFJJQ19HUk9VUF9PVEhFUhAI');

@$core.Deprecated('Use slowQuerySourceKindDescriptor instead')
const SlowQuerySourceKind$json = {
  '1': 'SlowQuerySourceKind',
  '2': [
    {'1': 'SLOW_QUERY_SOURCE_KIND_UNSPECIFIED', '2': 0},
    {'1': 'SLOW_QUERY_SOURCE_KIND_STATEMENT_SUMMARY', '2': 1},
    {'1': 'SLOW_QUERY_SOURCE_KIND_PROFILER', '2': 2},
    {'1': 'SLOW_QUERY_SOURCE_KIND_SLOWLOG', '2': 3},
    {'1': 'SLOW_QUERY_SOURCE_KIND_RUNNING', '2': 4},
  ],
};

/// Descriptor for `SlowQuerySourceKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List slowQuerySourceKindDescriptor = $convert.base64Decode(
    'ChNTbG93UXVlcnlTb3VyY2VLaW5kEiYKIlNMT1dfUVVFUllfU09VUkNFX0tJTkRfVU5TUEVDSU'
    'ZJRUQQABIsCihTTE9XX1FVRVJZX1NPVVJDRV9LSU5EX1NUQVRFTUVOVF9TVU1NQVJZEAESIwof'
    'U0xPV19RVUVSWV9TT1VSQ0VfS0lORF9QUk9GSUxFUhACEiIKHlNMT1dfUVVFUllfU09VUkNFX0'
    'tJTkRfU0xPV0xPRxADEiIKHlNMT1dfUVVFUllfU09VUkNFX0tJTkRfUlVOTklORxAE');

@$core.Deprecated('Use slowQuerySortDescriptor instead')
const SlowQuerySort$json = {
  '1': 'SlowQuerySort',
  '2': [
    {'1': 'SLOW_QUERY_SORT_UNSPECIFIED', '2': 0},
    {'1': 'SLOW_QUERY_SORT_TOTAL_TIME', '2': 1},
    {'1': 'SLOW_QUERY_SORT_MEAN_TIME', '2': 2},
    {'1': 'SLOW_QUERY_SORT_CALLS', '2': 3},
  ],
};

/// Descriptor for `SlowQuerySort`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List slowQuerySortDescriptor = $convert.base64Decode(
    'Cg1TbG93UXVlcnlTb3J0Eh8KG1NMT1dfUVVFUllfU09SVF9VTlNQRUNJRklFRBAAEh4KGlNMT1'
    'dfUVVFUllfU09SVF9UT1RBTF9USU1FEAESHQoZU0xPV19RVUVSWV9TT1JUX01FQU5fVElNRRAC'
    'EhkKFVNMT1dfUVVFUllfU09SVF9DQUxMUxAD');

@$core.Deprecated('Use topologyKindDescriptor instead')
const TopologyKind$json = {
  '1': 'TopologyKind',
  '2': [
    {'1': 'TOPOLOGY_KIND_UNSPECIFIED', '2': 0},
    {'1': 'TOPOLOGY_KIND_STANDALONE', '2': 1},
    {'1': 'TOPOLOGY_KIND_REPLICA_SET', '2': 2},
    {'1': 'TOPOLOGY_KIND_SHARDED', '2': 3},
    {'1': 'TOPOLOGY_KIND_PRIMARY_REPLICA', '2': 4},
    {'1': 'TOPOLOGY_KIND_REDIS_CLUSTER', '2': 5},
    {'1': 'TOPOLOGY_KIND_SENTINEL', '2': 6},
  ],
};

/// Descriptor for `TopologyKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List topologyKindDescriptor = $convert.base64Decode(
    'CgxUb3BvbG9neUtpbmQSHQoZVE9QT0xPR1lfS0lORF9VTlNQRUNJRklFRBAAEhwKGFRPUE9MT0'
    'dZX0tJTkRfU1RBTkRBTE9ORRABEh0KGVRPUE9MT0dZX0tJTkRfUkVQTElDQV9TRVQQAhIZChVU'
    'T1BPTE9HWV9LSU5EX1NIQVJERUQQAxIhCh1UT1BPTE9HWV9LSU5EX1BSSU1BUllfUkVQTElDQR'
    'AEEh8KG1RPUE9MT0dZX0tJTkRfUkVESVNfQ0xVU1RFUhAFEhoKFlRPUE9MT0dZX0tJTkRfU0VO'
    'VElORUwQBg==');

@$core.Deprecated('Use topologyGroupKindDescriptor instead')
const TopologyGroupKind$json = {
  '1': 'TopologyGroupKind',
  '2': [
    {'1': 'TOPOLOGY_GROUP_KIND_UNSPECIFIED', '2': 0},
    {'1': 'TOPOLOGY_GROUP_KIND_REPLICA_SET', '2': 1},
    {'1': 'TOPOLOGY_GROUP_KIND_SHARD', '2': 2},
    {'1': 'TOPOLOGY_GROUP_KIND_CONFIG', '2': 3},
    {'1': 'TOPOLOGY_GROUP_KIND_ROUTERS', '2': 4},
    {'1': 'TOPOLOGY_GROUP_KIND_SENTINELS', '2': 5},
  ],
};

/// Descriptor for `TopologyGroupKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List topologyGroupKindDescriptor = $convert.base64Decode(
    'ChFUb3BvbG9neUdyb3VwS2luZBIjCh9UT1BPTE9HWV9HUk9VUF9LSU5EX1VOU1BFQ0lGSUVEEA'
    'ASIwofVE9QT0xPR1lfR1JPVVBfS0lORF9SRVBMSUNBX1NFVBABEh0KGVRPUE9MT0dZX0dST1VQ'
    'X0tJTkRfU0hBUkQQAhIeChpUT1BPTE9HWV9HUk9VUF9LSU5EX0NPTkZJRxADEh8KG1RPUE9MT0'
    'dZX0dST1VQX0tJTkRfUk9VVEVSUxAEEiEKHVRPUE9MT0dZX0dST1VQX0tJTkRfU0VOVElORUxT'
    'EAU=');

@$core.Deprecated('Use topologyRoleDescriptor instead')
const TopologyRole$json = {
  '1': 'TopologyRole',
  '2': [
    {'1': 'TOPOLOGY_ROLE_UNSPECIFIED', '2': 0},
    {'1': 'TOPOLOGY_ROLE_PRIMARY', '2': 1},
    {'1': 'TOPOLOGY_ROLE_SECONDARY', '2': 2},
    {'1': 'TOPOLOGY_ROLE_ARBITER', '2': 3},
    {'1': 'TOPOLOGY_ROLE_HIDDEN', '2': 4},
    {'1': 'TOPOLOGY_ROLE_DELAYED', '2': 5},
    {'1': 'TOPOLOGY_ROLE_ROUTER', '2': 6},
    {'1': 'TOPOLOGY_ROLE_CONFIG', '2': 7},
    {'1': 'TOPOLOGY_ROLE_REPLICA', '2': 8},
    {'1': 'TOPOLOGY_ROLE_SENTINEL', '2': 9},
  ],
};

/// Descriptor for `TopologyRole`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List topologyRoleDescriptor = $convert.base64Decode(
    'CgxUb3BvbG9neVJvbGUSHQoZVE9QT0xPR1lfUk9MRV9VTlNQRUNJRklFRBAAEhkKFVRPUE9MT0'
    'dZX1JPTEVfUFJJTUFSWRABEhsKF1RPUE9MT0dZX1JPTEVfU0VDT05EQVJZEAISGQoVVE9QT0xP'
    'R1lfUk9MRV9BUkJJVEVSEAMSGAoUVE9QT0xPR1lfUk9MRV9ISURERU4QBBIZChVUT1BPTE9HWV'
    '9ST0xFX0RFTEFZRUQQBRIYChRUT1BPTE9HWV9ST0xFX1JPVVRFUhAGEhgKFFRPUE9MT0dZX1JP'
    'TEVfQ09ORklHEAcSGQoVVE9QT0xPR1lfUk9MRV9SRVBMSUNBEAgSGgoWVE9QT0xPR1lfUk9MRV'
    '9TRU5USU5FTBAJ');

@$core.Deprecated('Use monitorErrorDescriptor instead')
const MonitorError$json = {
  '1': 'MonitorError',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.MonitorErrorKind',
      '10': 'kind'
    },
    {'1': 'message', '3': 2, '4': 1, '5': 9, '10': 'message'},
    {'1': 'hint', '3': 3, '4': 1, '5': 9, '10': 'hint'},
    {'1': 'operation', '3': 4, '4': 1, '5': 9, '10': 'operation'},
  ],
};

/// Descriptor for `MonitorError`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List monitorErrorDescriptor = $convert.base64Decode(
    'CgxNb25pdG9yRXJyb3ISMQoEa2luZBgBIAEoDjIdLnF1ZXJhdnVlLnYxLk1vbml0b3JFcnJvck'
    'tpbmRSBGtpbmQSGAoHbWVzc2FnZRgCIAEoCVIHbWVzc2FnZRISCgRoaW50GAMgASgJUgRoaW50'
    'EhwKCW9wZXJhdGlvbhgEIAEoCVIJb3BlcmF0aW9u');

@$core.Deprecated('Use metricDescriptorDescriptor instead')
const MetricDescriptor$json = {
  '1': 'MetricDescriptor',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'label', '3': 2, '4': 1, '5': 9, '10': 'label'},
    {
      '1': 'unit',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.MetricUnit',
      '10': 'unit'
    },
    {
      '1': 'kind',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.MetricKind',
      '10': 'kind'
    },
    {
      '1': 'group',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.MetricGroup',
      '10': 'group'
    },
    {'1': 'description', '3': 6, '4': 1, '5': 9, '10': 'description'},
  ],
};

/// Descriptor for `MetricDescriptor`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List metricDescriptorDescriptor = $convert.base64Decode(
    'ChBNZXRyaWNEZXNjcmlwdG9yEhAKA2tleRgBIAEoCVIDa2V5EhQKBWxhYmVsGAIgASgJUgVsYW'
    'JlbBIrCgR1bml0GAMgASgOMhcucXVlcmF2dWUudjEuTWV0cmljVW5pdFIEdW5pdBIrCgRraW5k'
    'GAQgASgOMhcucXVlcmF2dWUudjEuTWV0cmljS2luZFIEa2luZBIuCgVncm91cBgFIAEoDjIYLn'
    'F1ZXJhdnVlLnYxLk1ldHJpY0dyb3VwUgVncm91cBIgCgtkZXNjcmlwdGlvbhgGIAEoCVILZGVz'
    'Y3JpcHRpb24=');

@$core.Deprecated('Use metricValueDescriptor instead')
const MetricValue$json = {
  '1': 'MetricValue',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 1, '9': 0, '10': 'value', '17': true},
  ],
  '8': [
    {'1': '_value'},
  ],
};

/// Descriptor for `MetricValue`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List metricValueDescriptor = $convert.base64Decode(
    'CgtNZXRyaWNWYWx1ZRIQCgNrZXkYASABKAlSA2tleRIZCgV2YWx1ZRgCIAEoAUgAUgV2YWx1ZY'
    'gBAUIICgZfdmFsdWU=');

@$core.Deprecated('Use metricSampleDescriptor instead')
const MetricSample$json = {
  '1': 'MetricSample',
  '2': [
    {'1': 'unix_ms', '3': 1, '4': 1, '5': 3, '10': 'unixMs'},
    {
      '1': 'values',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.MetricValue',
      '10': 'values'
    },
  ],
};

/// Descriptor for `MetricSample`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List metricSampleDescriptor = $convert.base64Decode(
    'CgxNZXRyaWNTYW1wbGUSFwoHdW5peF9tcxgBIAEoA1IGdW5peE1zEjAKBnZhbHVlcxgCIAMoCz'
    'IYLnF1ZXJhdnVlLnYxLk1ldHJpY1ZhbHVlUgZ2YWx1ZXM=');

@$core.Deprecated('Use listMetricsRequestDescriptor instead')
const ListMetricsRequest$json = {
  '1': 'ListMetricsRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
  ],
};

/// Descriptor for `ListMetricsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMetricsRequestDescriptor =
    $convert.base64Decode(
        'ChJMaXN0TWV0cmljc1JlcXVlc3QSHQoKc2Vzc2lvbl9pZBgBIAEoCVIJc2Vzc2lvbklk');

@$core.Deprecated('Use listMetricsResponseDescriptor instead')
const ListMetricsResponse$json = {
  '1': 'ListMetricsResponse',
  '2': [
    {
      '1': 'metrics',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.MetricDescriptor',
      '10': 'metrics'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.MonitorError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `ListMetricsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listMetricsResponseDescriptor = $convert.base64Decode(
    'ChNMaXN0TWV0cmljc1Jlc3BvbnNlEjcKB21ldHJpY3MYASADKAsyHS5xdWVyYXZ1ZS52MS5NZX'
    'RyaWNEZXNjcmlwdG9yUgdtZXRyaWNzEi8KBWVycm9yGAIgASgLMhkucXVlcmF2dWUudjEuTW9u'
    'aXRvckVycm9yUgVlcnJvcg==');

@$core.Deprecated('Use watchMetricsRequestDescriptor instead')
const WatchMetricsRequest$json = {
  '1': 'WatchMetricsRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
    {'1': 'interval_ms', '3': 2, '4': 1, '5': 13, '10': 'intervalMs'},
  ],
};

/// Descriptor for `WatchMetricsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List watchMetricsRequestDescriptor = $convert.base64Decode(
    'ChNXYXRjaE1ldHJpY3NSZXF1ZXN0Eh0KCnNlc3Npb25faWQYASABKAlSCXNlc3Npb25JZBIfCg'
    'tpbnRlcnZhbF9tcxgCIAEoDVIKaW50ZXJ2YWxNcw==');

@$core.Deprecated('Use metricBackfillDescriptor instead')
const MetricBackfill$json = {
  '1': 'MetricBackfill',
  '2': [
    {
      '1': 'metrics',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.MetricDescriptor',
      '10': 'metrics'
    },
    {
      '1': 'samples',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.MetricSample',
      '10': 'samples'
    },
    {'1': 'interval_ms', '3': 3, '4': 1, '5': 13, '10': 'intervalMs'},
  ],
};

/// Descriptor for `MetricBackfill`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List metricBackfillDescriptor = $convert.base64Decode(
    'Cg5NZXRyaWNCYWNrZmlsbBI3CgdtZXRyaWNzGAEgAygLMh0ucXVlcmF2dWUudjEuTWV0cmljRG'
    'VzY3JpcHRvclIHbWV0cmljcxIzCgdzYW1wbGVzGAIgAygLMhkucXVlcmF2dWUudjEuTWV0cmlj'
    'U2FtcGxlUgdzYW1wbGVzEh8KC2ludGVydmFsX21zGAMgASgNUgppbnRlcnZhbE1z');

@$core.Deprecated('Use watchMetricsResponseDescriptor instead')
const WatchMetricsResponse$json = {
  '1': 'WatchMetricsResponse',
  '2': [
    {
      '1': 'backfill',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.MetricBackfill',
      '9': 0,
      '10': 'backfill'
    },
    {
      '1': 'sample',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.MetricSample',
      '9': 0,
      '10': 'sample'
    },
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.MonitorError',
      '9': 0,
      '10': 'error'
    },
  ],
  '8': [
    {'1': 'event'},
  ],
};

/// Descriptor for `WatchMetricsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List watchMetricsResponseDescriptor = $convert.base64Decode(
    'ChRXYXRjaE1ldHJpY3NSZXNwb25zZRI5CghiYWNrZmlsbBgBIAEoCzIbLnF1ZXJhdnVlLnYxLk'
    '1ldHJpY0JhY2tmaWxsSABSCGJhY2tmaWxsEjMKBnNhbXBsZRgCIAEoCzIZLnF1ZXJhdnVlLnYx'
    'Lk1ldHJpY1NhbXBsZUgAUgZzYW1wbGUSMQoFZXJyb3IYAyABKAsyGS5xdWVyYXZ1ZS52MS5Nb2'
    '5pdG9yRXJyb3JIAFIFZXJyb3JCBwoFZXZlbnQ=');

@$core.Deprecated('Use activityDescriptor instead')
const Activity$json = {
  '1': 'Activity',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'user', '3': 2, '4': 1, '5': 9, '10': 'user'},
    {'1': 'database', '3': 3, '4': 1, '5': 9, '10': 'database'},
    {'1': 'client', '3': 4, '4': 1, '5': 9, '10': 'client'},
    {'1': 'state', '3': 5, '4': 1, '5': 9, '10': 'state'},
    {'1': 'query', '3': 6, '4': 1, '5': 9, '10': 'query'},
    {
      '1': 'started_unix_ms',
      '3': 7,
      '4': 1,
      '5': 3,
      '9': 0,
      '10': 'startedUnixMs',
      '17': true
    },
    {
      '1': 'duration_ms',
      '3': 8,
      '4': 1,
      '5': 1,
      '9': 1,
      '10': 'durationMs',
      '17': true
    },
    {'1': 'wait', '3': 9, '4': 1, '5': 9, '10': 'wait'},
    {
      '1': 'details',
      '3': 10,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.StatEntry',
      '10': 'details'
    },
    {'1': 'cancellable', '3': 11, '4': 1, '5': 8, '10': 'cancellable'},
  ],
  '8': [
    {'1': '_started_unix_ms'},
    {'1': '_duration_ms'},
  ],
};

/// Descriptor for `Activity`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List activityDescriptor = $convert.base64Decode(
    'CghBY3Rpdml0eRIOCgJpZBgBIAEoCVICaWQSEgoEdXNlchgCIAEoCVIEdXNlchIaCghkYXRhYm'
    'FzZRgDIAEoCVIIZGF0YWJhc2USFgoGY2xpZW50GAQgASgJUgZjbGllbnQSFAoFc3RhdGUYBSAB'
    'KAlSBXN0YXRlEhQKBXF1ZXJ5GAYgASgJUgVxdWVyeRIrCg9zdGFydGVkX3VuaXhfbXMYByABKA'
    'NIAFINc3RhcnRlZFVuaXhNc4gBARIkCgtkdXJhdGlvbl9tcxgIIAEoAUgBUgpkdXJhdGlvbk1z'
    'iAEBEhIKBHdhaXQYCSABKAlSBHdhaXQSMAoHZGV0YWlscxgKIAMoCzIWLnF1ZXJhdnVlLnYxLl'
    'N0YXRFbnRyeVIHZGV0YWlscxIgCgtjYW5jZWxsYWJsZRgLIAEoCFILY2FuY2VsbGFibGVCEgoQ'
    'X3N0YXJ0ZWRfdW5peF9tc0IOCgxfZHVyYXRpb25fbXM=');

@$core.Deprecated('Use listActivityRequestDescriptor instead')
const ListActivityRequest$json = {
  '1': 'ListActivityRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
    {'1': 'include_idle', '3': 2, '4': 1, '5': 8, '10': 'includeIdle'},
  ],
};

/// Descriptor for `ListActivityRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listActivityRequestDescriptor = $convert.base64Decode(
    'ChNMaXN0QWN0aXZpdHlSZXF1ZXN0Eh0KCnNlc3Npb25faWQYASABKAlSCXNlc3Npb25JZBIhCg'
    'xpbmNsdWRlX2lkbGUYAiABKAhSC2luY2x1ZGVJZGxl');

@$core.Deprecated('Use listActivityResponseDescriptor instead')
const ListActivityResponse$json = {
  '1': 'ListActivityResponse',
  '2': [
    {
      '1': 'activities',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Activity',
      '10': 'activities'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.MonitorError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `ListActivityResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listActivityResponseDescriptor = $convert.base64Decode(
    'ChRMaXN0QWN0aXZpdHlSZXNwb25zZRI1CgphY3Rpdml0aWVzGAEgAygLMhUucXVlcmF2dWUudj'
    'EuQWN0aXZpdHlSCmFjdGl2aXRpZXMSLwoFZXJyb3IYAiABKAsyGS5xdWVyYXZ1ZS52MS5Nb25p'
    'dG9yRXJyb3JSBWVycm9y');

@$core.Deprecated('Use cancelActivityRequestDescriptor instead')
const CancelActivityRequest$json = {
  '1': 'CancelActivityRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
    {'1': 'activity_id', '3': 2, '4': 1, '5': 9, '10': 'activityId'},
    {'1': 'terminate', '3': 3, '4': 1, '5': 8, '10': 'terminate'},
    {'1': 'confirmed', '3': 4, '4': 1, '5': 8, '10': 'confirmed'},
  ],
};

/// Descriptor for `CancelActivityRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cancelActivityRequestDescriptor = $convert.base64Decode(
    'ChVDYW5jZWxBY3Rpdml0eVJlcXVlc3QSHQoKc2Vzc2lvbl9pZBgBIAEoCVIJc2Vzc2lvbklkEh'
    '8KC2FjdGl2aXR5X2lkGAIgASgJUgphY3Rpdml0eUlkEhwKCXRlcm1pbmF0ZRgDIAEoCFIJdGVy'
    'bWluYXRlEhwKCWNvbmZpcm1lZBgEIAEoCFIJY29uZmlybWVk');

@$core.Deprecated('Use cancelActivityResponseDescriptor instead')
const CancelActivityResponse$json = {
  '1': 'CancelActivityResponse',
  '2': [
    {
      '1': 'error',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.MonitorError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `CancelActivityResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cancelActivityResponseDescriptor =
    $convert.base64Decode(
        'ChZDYW5jZWxBY3Rpdml0eVJlc3BvbnNlEi8KBWVycm9yGAEgASgLMhkucXVlcmF2dWUudjEuTW'
        '9uaXRvckVycm9yUgVlcnJvcg==');

@$core.Deprecated('Use slowQuerySourceDescriptor instead')
const SlowQuerySource$json = {
  '1': 'SlowQuerySource',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.SlowQuerySourceKind',
      '10': 'kind'
    },
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'available', '3': 3, '4': 1, '5': 8, '10': 'available'},
    {
      '1': 'reason',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.MonitorError',
      '10': 'reason'
    },
  ],
};

/// Descriptor for `SlowQuerySource`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slowQuerySourceDescriptor = $convert.base64Decode(
    'Cg9TbG93UXVlcnlTb3VyY2USNAoEa2luZBgBIAEoDjIgLnF1ZXJhdnVlLnYxLlNsb3dRdWVyeV'
    'NvdXJjZUtpbmRSBGtpbmQSEgoEbmFtZRgCIAEoCVIEbmFtZRIcCglhdmFpbGFibGUYAyABKAhS'
    'CWF2YWlsYWJsZRIxCgZyZWFzb24YBCABKAsyGS5xdWVyYXZ1ZS52MS5Nb25pdG9yRXJyb3JSBn'
    'JlYXNvbg==');

@$core.Deprecated('Use getSlowQuerySourcesRequestDescriptor instead')
const GetSlowQuerySourcesRequest$json = {
  '1': 'GetSlowQuerySourcesRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
  ],
};

/// Descriptor for `GetSlowQuerySourcesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getSlowQuerySourcesRequestDescriptor =
    $convert.base64Decode(
        'ChpHZXRTbG93UXVlcnlTb3VyY2VzUmVxdWVzdBIdCgpzZXNzaW9uX2lkGAEgASgJUglzZXNzaW'
        '9uSWQ=');

@$core.Deprecated('Use getSlowQuerySourcesResponseDescriptor instead')
const GetSlowQuerySourcesResponse$json = {
  '1': 'GetSlowQuerySourcesResponse',
  '2': [
    {
      '1': 'sources',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.SlowQuerySource',
      '10': 'sources'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.MonitorError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `GetSlowQuerySourcesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getSlowQuerySourcesResponseDescriptor =
    $convert.base64Decode(
        'ChtHZXRTbG93UXVlcnlTb3VyY2VzUmVzcG9uc2USNgoHc291cmNlcxgBIAMoCzIcLnF1ZXJhdn'
        'VlLnYxLlNsb3dRdWVyeVNvdXJjZVIHc291cmNlcxIvCgVlcnJvchgCIAEoCzIZLnF1ZXJhdnVl'
        'LnYxLk1vbml0b3JFcnJvclIFZXJyb3I=');

@$core.Deprecated('Use slowQueryDescriptor instead')
const SlowQuery$json = {
  '1': 'SlowQuery',
  '2': [
    {'1': 'fingerprint', '3': 1, '4': 1, '5': 9, '10': 'fingerprint'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '10': 'text'},
    {'1': 'sample', '3': 3, '4': 1, '5': 9, '10': 'sample'},
    {'1': 'calls', '3': 4, '4': 1, '5': 4, '9': 0, '10': 'calls', '17': true},
    {
      '1': 'total_ms',
      '3': 5,
      '4': 1,
      '5': 1,
      '9': 1,
      '10': 'totalMs',
      '17': true
    },
    {
      '1': 'mean_ms',
      '3': 6,
      '4': 1,
      '5': 1,
      '9': 2,
      '10': 'meanMs',
      '17': true
    },
    {'1': 'max_ms', '3': 7, '4': 1, '5': 1, '9': 3, '10': 'maxMs', '17': true},
    {'1': 'rows', '3': 8, '4': 1, '5': 4, '9': 4, '10': 'rows', '17': true},
    {'1': 'database', '3': 9, '4': 1, '5': 9, '10': 'database'},
    {'1': 'user', '3': 10, '4': 1, '5': 9, '10': 'user'},
    {
      '1': 'first_seen_unix_ms',
      '3': 11,
      '4': 1,
      '5': 3,
      '9': 5,
      '10': 'firstSeenUnixMs',
      '17': true
    },
    {
      '1': 'last_seen_unix_ms',
      '3': 12,
      '4': 1,
      '5': 3,
      '9': 6,
      '10': 'lastSeenUnixMs',
      '17': true
    },
    {
      '1': 'source',
      '3': 13,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.SlowQuerySourceKind',
      '10': 'source'
    },
    {'1': 'collection', '3': 14, '4': 1, '5': 9, '10': 'collection'},
    {
      '1': 'details',
      '3': 15,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.StatEntry',
      '10': 'details'
    },
  ],
  '8': [
    {'1': '_calls'},
    {'1': '_total_ms'},
    {'1': '_mean_ms'},
    {'1': '_max_ms'},
    {'1': '_rows'},
    {'1': '_first_seen_unix_ms'},
    {'1': '_last_seen_unix_ms'},
  ],
};

/// Descriptor for `SlowQuery`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List slowQueryDescriptor = $convert.base64Decode(
    'CglTbG93UXVlcnkSIAoLZmluZ2VycHJpbnQYASABKAlSC2ZpbmdlcnByaW50EhIKBHRleHQYAi'
    'ABKAlSBHRleHQSFgoGc2FtcGxlGAMgASgJUgZzYW1wbGUSGQoFY2FsbHMYBCABKARIAFIFY2Fs'
    'bHOIAQESHgoIdG90YWxfbXMYBSABKAFIAVIHdG90YWxNc4gBARIcCgdtZWFuX21zGAYgASgBSA'
    'JSBm1lYW5Nc4gBARIaCgZtYXhfbXMYByABKAFIA1IFbWF4TXOIAQESFwoEcm93cxgIIAEoBEgE'
    'UgRyb3dziAEBEhoKCGRhdGFiYXNlGAkgASgJUghkYXRhYmFzZRISCgR1c2VyGAogASgJUgR1c2'
    'VyEjAKEmZpcnN0X3NlZW5fdW5peF9tcxgLIAEoA0gFUg9maXJzdFNlZW5Vbml4TXOIAQESLgoR'
    'bGFzdF9zZWVuX3VuaXhfbXMYDCABKANIBlIObGFzdFNlZW5Vbml4TXOIAQESOAoGc291cmNlGA'
    '0gASgOMiAucXVlcmF2dWUudjEuU2xvd1F1ZXJ5U291cmNlS2luZFIGc291cmNlEh4KCmNvbGxl'
    'Y3Rpb24YDiABKAlSCmNvbGxlY3Rpb24SMAoHZGV0YWlscxgPIAMoCzIWLnF1ZXJhdnVlLnYxLl'
    'N0YXRFbnRyeVIHZGV0YWlsc0IICgZfY2FsbHNCCwoJX3RvdGFsX21zQgoKCF9tZWFuX21zQgkK'
    'B19tYXhfbXNCBwoFX3Jvd3NCFQoTX2ZpcnN0X3NlZW5fdW5peF9tc0IUChJfbGFzdF9zZWVuX3'
    'VuaXhfbXM=');

@$core.Deprecated('Use listSlowQueriesRequestDescriptor instead')
const ListSlowQueriesRequest$json = {
  '1': 'ListSlowQueriesRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
    {
      '1': 'sort',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.SlowQuerySort',
      '10': 'sort'
    },
    {'1': 'limit', '3': 3, '4': 1, '5': 13, '10': 'limit'},
    {'1': 'database', '3': 4, '4': 1, '5': 9, '10': 'database'},
    {
      '1': 'sources',
      '3': 5,
      '4': 3,
      '5': 14,
      '6': '.queravue.v1.SlowQuerySourceKind',
      '10': 'sources'
    },
  ],
};

/// Descriptor for `ListSlowQueriesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSlowQueriesRequestDescriptor = $convert.base64Decode(
    'ChZMaXN0U2xvd1F1ZXJpZXNSZXF1ZXN0Eh0KCnNlc3Npb25faWQYASABKAlSCXNlc3Npb25JZB'
    'IuCgRzb3J0GAIgASgOMhoucXVlcmF2dWUudjEuU2xvd1F1ZXJ5U29ydFIEc29ydBIUCgVsaW1p'
    'dBgDIAEoDVIFbGltaXQSGgoIZGF0YWJhc2UYBCABKAlSCGRhdGFiYXNlEjoKB3NvdXJjZXMYBS'
    'ADKA4yIC5xdWVyYXZ1ZS52MS5TbG93UXVlcnlTb3VyY2VLaW5kUgdzb3VyY2Vz');

@$core.Deprecated('Use listSlowQueriesResponseDescriptor instead')
const ListSlowQueriesResponse$json = {
  '1': 'ListSlowQueriesResponse',
  '2': [
    {
      '1': 'queries',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.SlowQuery',
      '10': 'queries'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.MonitorError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `ListSlowQueriesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listSlowQueriesResponseDescriptor = $convert.base64Decode(
    'ChdMaXN0U2xvd1F1ZXJpZXNSZXNwb25zZRIwCgdxdWVyaWVzGAEgAygLMhYucXVlcmF2dWUudj'
    'EuU2xvd1F1ZXJ5UgdxdWVyaWVzEi8KBWVycm9yGAIgASgLMhkucXVlcmF2dWUudjEuTW9uaXRv'
    'ckVycm9yUgVlcnJvcg==');

@$core.Deprecated('Use topologyMemberDescriptor instead')
const TopologyMember$json = {
  '1': 'TopologyMember',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'address', '3': 2, '4': 1, '5': 9, '10': 'address'},
    {
      '1': 'role',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.TopologyRole',
      '10': 'role'
    },
    {'1': 'state', '3': 4, '4': 1, '5': 9, '10': 'state'},
    {'1': 'healthy', '3': 5, '4': 1, '5': 8, '10': 'healthy'},
    {
      '1': 'lag_seconds',
      '3': 6,
      '4': 1,
      '5': 1,
      '9': 0,
      '10': 'lagSeconds',
      '17': true
    },
    {'1': 'sync_source', '3': 7, '4': 1, '5': 9, '10': 'syncSource'},
    {
      '1': 'priority',
      '3': 8,
      '4': 1,
      '5': 1,
      '9': 1,
      '10': 'priority',
      '17': true
    },
    {'1': 'votes', '3': 9, '4': 1, '5': 13, '9': 2, '10': 'votes', '17': true},
    {'1': 'version', '3': 10, '4': 1, '5': 9, '10': 'version'},
    {
      '1': 'uptime_seconds',
      '3': 11,
      '4': 1,
      '5': 4,
      '9': 3,
      '10': 'uptimeSeconds',
      '17': true
    },
    {'1': 'is_current', '3': 12, '4': 1, '5': 8, '10': 'isCurrent'},
    {
      '1': 'details',
      '3': 13,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.StatEntry',
      '10': 'details'
    },
  ],
  '8': [
    {'1': '_lag_seconds'},
    {'1': '_priority'},
    {'1': '_votes'},
    {'1': '_uptime_seconds'},
  ],
};

/// Descriptor for `TopologyMember`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List topologyMemberDescriptor = $convert.base64Decode(
    'Cg5Ub3BvbG9neU1lbWJlchIOCgJpZBgBIAEoCVICaWQSGAoHYWRkcmVzcxgCIAEoCVIHYWRkcm'
    'VzcxItCgRyb2xlGAMgASgOMhkucXVlcmF2dWUudjEuVG9wb2xvZ3lSb2xlUgRyb2xlEhQKBXN0'
    'YXRlGAQgASgJUgVzdGF0ZRIYCgdoZWFsdGh5GAUgASgIUgdoZWFsdGh5EiQKC2xhZ19zZWNvbm'
    'RzGAYgASgBSABSCmxhZ1NlY29uZHOIAQESHwoLc3luY19zb3VyY2UYByABKAlSCnN5bmNTb3Vy'
    'Y2USHwoIcHJpb3JpdHkYCCABKAFIAVIIcHJpb3JpdHmIAQESGQoFdm90ZXMYCSABKA1IAlIFdm'
    '90ZXOIAQESGAoHdmVyc2lvbhgKIAEoCVIHdmVyc2lvbhIqCg51cHRpbWVfc2Vjb25kcxgLIAEo'
    'BEgDUg11cHRpbWVTZWNvbmRziAEBEh0KCmlzX2N1cnJlbnQYDCABKAhSCWlzQ3VycmVudBIwCg'
    'dkZXRhaWxzGA0gAygLMhYucXVlcmF2dWUudjEuU3RhdEVudHJ5UgdkZXRhaWxzQg4KDF9sYWdf'
    'c2Vjb25kc0ILCglfcHJpb3JpdHlCCAoGX3ZvdGVzQhEKD191cHRpbWVfc2Vjb25kcw==');

@$core.Deprecated('Use topologyGroupDescriptor instead')
const TopologyGroup$json = {
  '1': 'TopologyGroup',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'kind',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.TopologyGroupKind',
      '10': 'kind'
    },
    {
      '1': 'members',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.TopologyMember',
      '10': 'members'
    },
    {
      '1': 'details',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.StatEntry',
      '10': 'details'
    },
  ],
};

/// Descriptor for `TopologyGroup`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List topologyGroupDescriptor = $convert.base64Decode(
    'Cg1Ub3BvbG9neUdyb3VwEhIKBG5hbWUYASABKAlSBG5hbWUSMgoEa2luZBgCIAEoDjIeLnF1ZX'
    'JhdnVlLnYxLlRvcG9sb2d5R3JvdXBLaW5kUgRraW5kEjUKB21lbWJlcnMYAyADKAsyGy5xdWVy'
    'YXZ1ZS52MS5Ub3BvbG9neU1lbWJlclIHbWVtYmVycxIwCgdkZXRhaWxzGAQgAygLMhYucXVlcm'
    'F2dWUudjEuU3RhdEVudHJ5UgdkZXRhaWxz');

@$core.Deprecated('Use topologyDescriptor instead')
const Topology$json = {
  '1': 'Topology',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.TopologyKind',
      '10': 'kind'
    },
    {
      '1': 'groups',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.TopologyGroup',
      '10': 'groups'
    },
    {'1': 'current_member_id', '3': 3, '4': 1, '5': 9, '10': 'currentMemberId'},
    {'1': 'read_preference', '3': 4, '4': 1, '5': 9, '10': 'readPreference'},
    {
      '1': 'details',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.StatEntry',
      '10': 'details'
    },
  ],
};

/// Descriptor for `Topology`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List topologyDescriptor = $convert.base64Decode(
    'CghUb3BvbG9neRItCgRraW5kGAEgASgOMhkucXVlcmF2dWUudjEuVG9wb2xvZ3lLaW5kUgRraW'
    '5kEjIKBmdyb3VwcxgCIAMoCzIaLnF1ZXJhdnVlLnYxLlRvcG9sb2d5R3JvdXBSBmdyb3VwcxIq'
    'ChFjdXJyZW50X21lbWJlcl9pZBgDIAEoCVIPY3VycmVudE1lbWJlcklkEicKD3JlYWRfcHJlZm'
    'VyZW5jZRgEIAEoCVIOcmVhZFByZWZlcmVuY2USMAoHZGV0YWlscxgFIAMoCzIWLnF1ZXJhdnVl'
    'LnYxLlN0YXRFbnRyeVIHZGV0YWlscw==');

@$core.Deprecated('Use getTopologyRequestDescriptor instead')
const GetTopologyRequest$json = {
  '1': 'GetTopologyRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
  ],
};

/// Descriptor for `GetTopologyRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getTopologyRequestDescriptor =
    $convert.base64Decode(
        'ChJHZXRUb3BvbG9neVJlcXVlc3QSHQoKc2Vzc2lvbl9pZBgBIAEoCVIJc2Vzc2lvbklk');

@$core.Deprecated('Use getTopologyResponseDescriptor instead')
const GetTopologyResponse$json = {
  '1': 'GetTopologyResponse',
  '2': [
    {
      '1': 'topology',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.Topology',
      '10': 'topology'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.MonitorError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `GetTopologyResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getTopologyResponseDescriptor = $convert.base64Decode(
    'ChNHZXRUb3BvbG9neVJlc3BvbnNlEjEKCHRvcG9sb2d5GAEgASgLMhUucXVlcmF2dWUudjEuVG'
    '9wb2xvZ3lSCHRvcG9sb2d5Ei8KBWVycm9yGAIgASgLMhkucXVlcmF2dWUudjEuTW9uaXRvckVy'
    'cm9yUgVlcnJvcg==');
