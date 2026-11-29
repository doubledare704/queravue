// This is a generated file - do not edit.
//
// Generated from queravue/v1/explain.proto.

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

@$core.Deprecated('Use explainModeDescriptor instead')
const ExplainMode$json = {
  '1': 'ExplainMode',
  '2': [
    {'1': 'EXPLAIN_MODE_UNSPECIFIED', '2': 0},
    {'1': 'EXPLAIN_MODE_ESTIMATE', '2': 1},
    {'1': 'EXPLAIN_MODE_ANALYZE', '2': 2},
  ],
};

/// Descriptor for `ExplainMode`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List explainModeDescriptor = $convert.base64Decode(
    'CgtFeHBsYWluTW9kZRIcChhFWFBMQUlOX01PREVfVU5TUEVDSUZJRUQQABIZChVFWFBMQUlOX0'
    '1PREVfRVNUSU1BVEUQARIYChRFWFBMQUlOX01PREVfQU5BTFlaRRAC');

@$core.Deprecated('Use explainErrorKindDescriptor instead')
const ExplainErrorKind$json = {
  '1': 'ExplainErrorKind',
  '2': [
    {'1': 'EXPLAIN_ERROR_KIND_UNSPECIFIED', '2': 0},
    {'1': 'EXPLAIN_ERROR_KIND_CONFIRMATION_REQUIRED', '2': 1},
    {'1': 'EXPLAIN_ERROR_KIND_UNSUPPORTED', '2': 2},
    {'1': 'EXPLAIN_ERROR_KIND_INVALID', '2': 3},
    {'1': 'EXPLAIN_ERROR_KIND_SERVER', '2': 4},
    {'1': 'EXPLAIN_ERROR_KIND_CANCELED', '2': 5},
    {'1': 'EXPLAIN_ERROR_KIND_TIMEOUT', '2': 6},
  ],
};

/// Descriptor for `ExplainErrorKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List explainErrorKindDescriptor = $convert.base64Decode(
    'ChBFeHBsYWluRXJyb3JLaW5kEiIKHkVYUExBSU5fRVJST1JfS0lORF9VTlNQRUNJRklFRBAAEi'
    'wKKEVYUExBSU5fRVJST1JfS0lORF9DT05GSVJNQVRJT05fUkVRVUlSRUQQARIiCh5FWFBMQUlO'
    'X0VSUk9SX0tJTkRfVU5TVVBQT1JURUQQAhIeChpFWFBMQUlOX0VSUk9SX0tJTkRfSU5WQUxJRB'
    'ADEh0KGUVYUExBSU5fRVJST1JfS0lORF9TRVJWRVIQBBIfChtFWFBMQUlOX0VSUk9SX0tJTkRf'
    'Q0FOQ0VMRUQQBRIeChpFWFBMQUlOX0VSUk9SX0tJTkRfVElNRU9VVBAG');

@$core.Deprecated('Use planOperationDescriptor instead')
const PlanOperation$json = {
  '1': 'PlanOperation',
  '2': [
    {'1': 'PLAN_OPERATION_UNSPECIFIED', '2': 0},
    {'1': 'PLAN_OPERATION_SCAN', '2': 1},
    {'1': 'PLAN_OPERATION_INDEX_SCAN', '2': 2},
    {'1': 'PLAN_OPERATION_INDEX_ONLY_SCAN', '2': 3},
    {'1': 'PLAN_OPERATION_LOOKUP', '2': 4},
    {'1': 'PLAN_OPERATION_JOIN', '2': 5},
    {'1': 'PLAN_OPERATION_SORT', '2': 6},
    {'1': 'PLAN_OPERATION_AGGREGATE', '2': 7},
    {'1': 'PLAN_OPERATION_FILTER', '2': 8},
    {'1': 'PLAN_OPERATION_LIMIT', '2': 9},
    {'1': 'PLAN_OPERATION_MATERIALIZE', '2': 10},
    {'1': 'PLAN_OPERATION_UNION', '2': 11},
    {'1': 'PLAN_OPERATION_EXCHANGE', '2': 12},
    {'1': 'PLAN_OPERATION_WRITE', '2': 13},
    {'1': 'PLAN_OPERATION_OTHER', '2': 14},
  ],
};

/// Descriptor for `PlanOperation`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List planOperationDescriptor = $convert.base64Decode(
    'Cg1QbGFuT3BlcmF0aW9uEh4KGlBMQU5fT1BFUkFUSU9OX1VOU1BFQ0lGSUVEEAASFwoTUExBTl'
    '9PUEVSQVRJT05fU0NBThABEh0KGVBMQU5fT1BFUkFUSU9OX0lOREVYX1NDQU4QAhIiCh5QTEFO'
    'X09QRVJBVElPTl9JTkRFWF9PTkxZX1NDQU4QAxIZChVQTEFOX09QRVJBVElPTl9MT09LVVAQBB'
    'IXChNQTEFOX09QRVJBVElPTl9KT0lOEAUSFwoTUExBTl9PUEVSQVRJT05fU09SVBAGEhwKGFBM'
    'QU5fT1BFUkFUSU9OX0FHR1JFR0FURRAHEhkKFVBMQU5fT1BFUkFUSU9OX0ZJTFRFUhAIEhgKFF'
    'BMQU5fT1BFUkFUSU9OX0xJTUlUEAkSHgoaUExBTl9PUEVSQVRJT05fTUFURVJJQUxJWkUQChIY'
    'ChRQTEFOX09QRVJBVElPTl9VTklPThALEhsKF1BMQU5fT1BFUkFUSU9OX0VYQ0hBTkdFEAwSGA'
    'oUUExBTl9PUEVSQVRJT05fV1JJVEUQDRIYChRQTEFOX09QRVJBVElPTl9PVEhFUhAO');

@$core.Deprecated('Use planFindingKindDescriptor instead')
const PlanFindingKind$json = {
  '1': 'PlanFindingKind',
  '2': [
    {'1': 'PLAN_FINDING_KIND_UNSPECIFIED', '2': 0},
    {'1': 'PLAN_FINDING_KIND_HOTTEST_NODE', '2': 1},
    {'1': 'PLAN_FINDING_KIND_FULL_SCAN_LARGE', '2': 2},
    {'1': 'PLAN_FINDING_KIND_MISESTIMATE', '2': 3},
    {'1': 'PLAN_FINDING_KIND_SORT_SPILL', '2': 4},
    {'1': 'PLAN_FINDING_KIND_NO_INDEX_FOR_FILTER', '2': 5},
  ],
};

/// Descriptor for `PlanFindingKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List planFindingKindDescriptor = $convert.base64Decode(
    'Cg9QbGFuRmluZGluZ0tpbmQSIQodUExBTl9GSU5ESU5HX0tJTkRfVU5TUEVDSUZJRUQQABIiCh'
    '5QTEFOX0ZJTkRJTkdfS0lORF9IT1RURVNUX05PREUQARIlCiFQTEFOX0ZJTkRJTkdfS0lORF9G'
    'VUxMX1NDQU5fTEFSR0UQAhIhCh1QTEFOX0ZJTkRJTkdfS0lORF9NSVNFU1RJTUFURRADEiAKHF'
    'BMQU5fRklORElOR19LSU5EX1NPUlRfU1BJTEwQBBIpCiVQTEFOX0ZJTkRJTkdfS0lORF9OT19J'
    'TkRFWF9GT1JfRklMVEVSEAU=');

@$core.Deprecated('Use planRawFormatDescriptor instead')
const PlanRawFormat$json = {
  '1': 'PlanRawFormat',
  '2': [
    {'1': 'PLAN_RAW_FORMAT_UNSPECIFIED', '2': 0},
    {'1': 'PLAN_RAW_FORMAT_TEXT', '2': 1},
    {'1': 'PLAN_RAW_FORMAT_JSON', '2': 2},
    {'1': 'PLAN_RAW_FORMAT_XML', '2': 3},
  ],
};

/// Descriptor for `PlanRawFormat`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List planRawFormatDescriptor = $convert.base64Decode(
    'Cg1QbGFuUmF3Rm9ybWF0Eh8KG1BMQU5fUkFXX0ZPUk1BVF9VTlNQRUNJRklFRBAAEhgKFFBMQU'
    '5fUkFXX0ZPUk1BVF9URVhUEAESGAoUUExBTl9SQVdfRk9STUFUX0pTT04QAhIXChNQTEFOX1JB'
    'V19GT1JNQVRfWE1MEAM=');

@$core.Deprecated('Use explainErrorDescriptor instead')
const ExplainError$json = {
  '1': 'ExplainError',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.ExplainErrorKind',
      '10': 'kind'
    },
    {'1': 'message', '3': 2, '4': 1, '5': 9, '10': 'message'},
    {'1': 'operation', '3': 3, '4': 1, '5': 9, '10': 'operation'},
  ],
};

/// Descriptor for `ExplainError`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List explainErrorDescriptor = $convert.base64Decode(
    'CgxFeHBsYWluRXJyb3ISMQoEa2luZBgBIAEoDjIdLnF1ZXJhdnVlLnYxLkV4cGxhaW5FcnJvck'
    'tpbmRSBGtpbmQSGAoHbWVzc2FnZRgCIAEoCVIHbWVzc2FnZRIcCglvcGVyYXRpb24YAyABKAlS'
    'CW9wZXJhdGlvbg==');

@$core.Deprecated('Use getExplainOptionsRequestDescriptor instead')
const GetExplainOptionsRequest$json = {
  '1': 'GetExplainOptionsRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
  ],
};

/// Descriptor for `GetExplainOptionsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getExplainOptionsRequestDescriptor =
    $convert.base64Decode(
        'ChhHZXRFeHBsYWluT3B0aW9uc1JlcXVlc3QSHQoKc2Vzc2lvbl9pZBgBIAEoCVIJc2Vzc2lvbk'
        'lk');

@$core.Deprecated('Use getExplainOptionsResponseDescriptor instead')
const GetExplainOptionsResponse$json = {
  '1': 'GetExplainOptionsResponse',
  '2': [
    {
      '1': 'modes',
      '3': 1,
      '4': 3,
      '5': 14,
      '6': '.queravue.v1.ExplainMode',
      '10': 'modes'
    },
    {'1': 'analyze_writes', '3': 2, '4': 1, '5': 8, '10': 'analyzeWrites'},
  ],
};

/// Descriptor for `GetExplainOptionsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getExplainOptionsResponseDescriptor = $convert.base64Decode(
    'ChlHZXRFeHBsYWluT3B0aW9uc1Jlc3BvbnNlEi4KBW1vZGVzGAEgAygOMhgucXVlcmF2dWUudj'
    'EuRXhwbGFpbk1vZGVSBW1vZGVzEiUKDmFuYWx5emVfd3JpdGVzGAIgASgIUg1hbmFseXplV3Jp'
    'dGVz');

@$core.Deprecated('Use sqlExplainTargetDescriptor instead')
const SqlExplainTarget$json = {
  '1': 'SqlExplainTarget',
  '2': [
    {'1': 'text', '3': 1, '4': 1, '5': 9, '10': 'text'},
    {'1': 'database', '3': 2, '4': 1, '5': 9, '10': 'database'},
  ],
};

/// Descriptor for `SqlExplainTarget`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List sqlExplainTargetDescriptor = $convert.base64Decode(
    'ChBTcWxFeHBsYWluVGFyZ2V0EhIKBHRleHQYASABKAlSBHRleHQSGgoIZGF0YWJhc2UYAiABKA'
    'lSCGRhdGFiYXNl');

@$core.Deprecated('Use mongoExplainTargetDescriptor instead')
const MongoExplainTarget$json = {
  '1': 'MongoExplainTarget',
  '2': [
    {'1': 'database', '3': 1, '4': 1, '5': 9, '10': 'database'},
    {'1': 'collection', '3': 2, '4': 1, '5': 9, '10': 'collection'},
    {'1': 'command', '3': 3, '4': 1, '5': 9, '10': 'command'},
    {'1': 'body_json', '3': 4, '4': 1, '5': 9, '10': 'bodyJson'},
  ],
};

/// Descriptor for `MongoExplainTarget`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List mongoExplainTargetDescriptor = $convert.base64Decode(
    'ChJNb25nb0V4cGxhaW5UYXJnZXQSGgoIZGF0YWJhc2UYASABKAlSCGRhdGFiYXNlEh4KCmNvbG'
    'xlY3Rpb24YAiABKAlSCmNvbGxlY3Rpb24SGAoHY29tbWFuZBgDIAEoCVIHY29tbWFuZBIbCgli'
    'b2R5X2pzb24YBCABKAlSCGJvZHlKc29u');

@$core.Deprecated('Use explainTargetDescriptor instead')
const ExplainTarget$json = {
  '1': 'ExplainTarget',
  '2': [
    {
      '1': 'sql',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.SqlExplainTarget',
      '9': 0,
      '10': 'sql'
    },
    {
      '1': 'mongo',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.MongoExplainTarget',
      '9': 0,
      '10': 'mongo'
    },
  ],
  '8': [
    {'1': 'target'},
  ],
};

/// Descriptor for `ExplainTarget`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List explainTargetDescriptor = $convert.base64Decode(
    'Cg1FeHBsYWluVGFyZ2V0EjEKA3NxbBgBIAEoCzIdLnF1ZXJhdnVlLnYxLlNxbEV4cGxhaW5UYX'
    'JnZXRIAFIDc3FsEjcKBW1vbmdvGAIgASgLMh8ucXVlcmF2dWUudjEuTW9uZ29FeHBsYWluVGFy'
    'Z2V0SABSBW1vbmdvQggKBnRhcmdldA==');

@$core.Deprecated('Use explainRequestDescriptor instead')
const ExplainRequest$json = {
  '1': 'ExplainRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
    {
      '1': 'target',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ExplainTarget',
      '10': 'target'
    },
    {
      '1': 'mode',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.ExplainMode',
      '10': 'mode'
    },
    {'1': 'confirmed', '3': 4, '4': 1, '5': 8, '10': 'confirmed'},
  ],
};

/// Descriptor for `ExplainRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List explainRequestDescriptor = $convert.base64Decode(
    'Cg5FeHBsYWluUmVxdWVzdBIdCgpzZXNzaW9uX2lkGAEgASgJUglzZXNzaW9uSWQSMgoGdGFyZ2'
    'V0GAIgASgLMhoucXVlcmF2dWUudjEuRXhwbGFpblRhcmdldFIGdGFyZ2V0EiwKBG1vZGUYAyAB'
    'KA4yGC5xdWVyYXZ1ZS52MS5FeHBsYWluTW9kZVIEbW9kZRIcCgljb25maXJtZWQYBCABKAhSCW'
    'NvbmZpcm1lZA==');

@$core.Deprecated('Use explainResponseDescriptor instead')
const ExplainResponse$json = {
  '1': 'ExplainResponse',
  '2': [
    {
      '1': 'plan',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.Plan',
      '9': 0,
      '10': 'plan'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ExplainError',
      '9': 0,
      '10': 'error'
    },
  ],
  '8': [
    {'1': 'result'},
  ],
};

/// Descriptor for `ExplainResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List explainResponseDescriptor = $convert.base64Decode(
    'Cg9FeHBsYWluUmVzcG9uc2USJwoEcGxhbhgBIAEoCzIRLnF1ZXJhdnVlLnYxLlBsYW5IAFIEcG'
    'xhbhIxCgVlcnJvchgCIAEoCzIZLnF1ZXJhdnVlLnYxLkV4cGxhaW5FcnJvckgAUgVlcnJvckII'
    'CgZyZXN1bHQ=');

@$core.Deprecated('Use planNodeDescriptor instead')
const PlanNode$json = {
  '1': 'PlanNode',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'operation',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.PlanOperation',
      '10': 'operation'
    },
    {'1': 'label', '3': 3, '4': 1, '5': 9, '10': 'label'},
    {'1': 'object', '3': 4, '4': 1, '5': 9, '10': 'object'},
    {'1': 'index', '3': 5, '4': 1, '5': 9, '10': 'index'},
    {
      '1': 'estimated_rows',
      '3': 6,
      '4': 1,
      '5': 1,
      '9': 0,
      '10': 'estimatedRows',
      '17': true
    },
    {
      '1': 'estimated_startup_cost',
      '3': 7,
      '4': 1,
      '5': 1,
      '9': 1,
      '10': 'estimatedStartupCost',
      '17': true
    },
    {
      '1': 'estimated_total_cost',
      '3': 8,
      '4': 1,
      '5': 1,
      '9': 2,
      '10': 'estimatedTotalCost',
      '17': true
    },
    {
      '1': 'actual_rows',
      '3': 9,
      '4': 1,
      '5': 1,
      '9': 3,
      '10': 'actualRows',
      '17': true
    },
    {
      '1': 'actual_loops',
      '3': 10,
      '4': 1,
      '5': 1,
      '9': 4,
      '10': 'actualLoops',
      '17': true
    },
    {
      '1': 'actual_total_ms',
      '3': 11,
      '4': 1,
      '5': 1,
      '9': 5,
      '10': 'actualTotalMs',
      '17': true
    },
    {
      '1': 'self_ms',
      '3': 12,
      '4': 1,
      '5': 1,
      '9': 6,
      '10': 'selfMs',
      '17': true
    },
    {
      '1': 'time_share',
      '3': 13,
      '4': 1,
      '5': 1,
      '9': 7,
      '10': 'timeShare',
      '17': true
    },
    {
      '1': 'misestimate_factor',
      '3': 14,
      '4': 1,
      '5': 1,
      '9': 8,
      '10': 'misestimateFactor',
      '17': true
    },
    {'1': 'io', '3': 15, '4': 1, '5': 9, '10': 'io'},
    {
      '1': 'details',
      '3': 16,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.StatEntry',
      '10': 'details'
    },
    {
      '1': 'children',
      '3': 17,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.PlanNode',
      '10': 'children'
    },
  ],
  '8': [
    {'1': '_estimated_rows'},
    {'1': '_estimated_startup_cost'},
    {'1': '_estimated_total_cost'},
    {'1': '_actual_rows'},
    {'1': '_actual_loops'},
    {'1': '_actual_total_ms'},
    {'1': '_self_ms'},
    {'1': '_time_share'},
    {'1': '_misestimate_factor'},
  ],
};

/// Descriptor for `PlanNode`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List planNodeDescriptor = $convert.base64Decode(
    'CghQbGFuTm9kZRIOCgJpZBgBIAEoCVICaWQSOAoJb3BlcmF0aW9uGAIgASgOMhoucXVlcmF2dW'
    'UudjEuUGxhbk9wZXJhdGlvblIJb3BlcmF0aW9uEhQKBWxhYmVsGAMgASgJUgVsYWJlbBIWCgZv'
    'YmplY3QYBCABKAlSBm9iamVjdBIUCgVpbmRleBgFIAEoCVIFaW5kZXgSKgoOZXN0aW1hdGVkX3'
    'Jvd3MYBiABKAFIAFINZXN0aW1hdGVkUm93c4gBARI5ChZlc3RpbWF0ZWRfc3RhcnR1cF9jb3N0'
    'GAcgASgBSAFSFGVzdGltYXRlZFN0YXJ0dXBDb3N0iAEBEjUKFGVzdGltYXRlZF90b3RhbF9jb3'
    'N0GAggASgBSAJSEmVzdGltYXRlZFRvdGFsQ29zdIgBARIkCgthY3R1YWxfcm93cxgJIAEoAUgD'
    'UgphY3R1YWxSb3dziAEBEiYKDGFjdHVhbF9sb29wcxgKIAEoAUgEUgthY3R1YWxMb29wc4gBAR'
    'IrCg9hY3R1YWxfdG90YWxfbXMYCyABKAFIBVINYWN0dWFsVG90YWxNc4gBARIcCgdzZWxmX21z'
    'GAwgASgBSAZSBnNlbGZNc4gBARIiCgp0aW1lX3NoYXJlGA0gASgBSAdSCXRpbWVTaGFyZYgBAR'
    'IyChJtaXNlc3RpbWF0ZV9mYWN0b3IYDiABKAFICFIRbWlzZXN0aW1hdGVGYWN0b3KIAQESDgoC'
    'aW8YDyABKAlSAmlvEjAKB2RldGFpbHMYECADKAsyFi5xdWVyYXZ1ZS52MS5TdGF0RW50cnlSB2'
    'RldGFpbHMSMQoIY2hpbGRyZW4YESADKAsyFS5xdWVyYXZ1ZS52MS5QbGFuTm9kZVIIY2hpbGRy'
    'ZW5CEQoPX2VzdGltYXRlZF9yb3dzQhkKF19lc3RpbWF0ZWRfc3RhcnR1cF9jb3N0QhcKFV9lc3'
    'RpbWF0ZWRfdG90YWxfY29zdEIOCgxfYWN0dWFsX3Jvd3NCDwoNX2FjdHVhbF9sb29wc0ISChBf'
    'YWN0dWFsX3RvdGFsX21zQgoKCF9zZWxmX21zQg0KC190aW1lX3NoYXJlQhUKE19taXNlc3RpbW'
    'F0ZV9mYWN0b3I=');

@$core.Deprecated('Use planFindingDescriptor instead')
const PlanFinding$json = {
  '1': 'PlanFinding',
  '2': [
    {'1': 'node_id', '3': 1, '4': 1, '5': 9, '10': 'nodeId'},
    {
      '1': 'kind',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.PlanFindingKind',
      '10': 'kind'
    },
    {'1': 'message', '3': 3, '4': 1, '5': 9, '10': 'message'},
  ],
};

/// Descriptor for `PlanFinding`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List planFindingDescriptor = $convert.base64Decode(
    'CgtQbGFuRmluZGluZxIXCgdub2RlX2lkGAEgASgJUgZub2RlSWQSMAoEa2luZBgCIAEoDjIcLn'
    'F1ZXJhdnVlLnYxLlBsYW5GaW5kaW5nS2luZFIEa2luZBIYCgdtZXNzYWdlGAMgASgJUgdtZXNz'
    'YWdl');

@$core.Deprecated('Use shardPlanDescriptor instead')
const ShardPlan$json = {
  '1': 'ShardPlan',
  '2': [
    {'1': 'shard', '3': 1, '4': 1, '5': 9, '10': 'shard'},
    {
      '1': 'root',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PlanNode',
      '10': 'root'
    },
  ],
};

/// Descriptor for `ShardPlan`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List shardPlanDescriptor = $convert.base64Decode(
    'CglTaGFyZFBsYW4SFAoFc2hhcmQYASABKAlSBXNoYXJkEikKBHJvb3QYAiABKAsyFS5xdWVyYX'
    'Z1ZS52MS5QbGFuTm9kZVIEcm9vdA==');

@$core.Deprecated('Use planDescriptor instead')
const Plan$json = {
  '1': 'Plan',
  '2': [
    {
      '1': 'root',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PlanNode',
      '10': 'root'
    },
    {
      '1': 'mode',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.ExplainMode',
      '10': 'mode'
    },
    {
      '1': 'planning_ms',
      '3': 3,
      '4': 1,
      '5': 1,
      '9': 0,
      '10': 'planningMs',
      '17': true
    },
    {
      '1': 'execution_ms',
      '3': 4,
      '4': 1,
      '5': 1,
      '9': 1,
      '10': 'executionMs',
      '17': true
    },
    {
      '1': 'rejected',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.PlanNode',
      '10': 'rejected'
    },
    {
      '1': 'shards',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.ShardPlan',
      '10': 'shards'
    },
    {
      '1': 'findings',
      '3': 7,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.PlanFinding',
      '10': 'findings'
    },
    {'1': 'warnings', '3': 8, '4': 3, '5': 9, '10': 'warnings'},
    {'1': 'raw', '3': 9, '4': 1, '5': 9, '10': 'raw'},
    {
      '1': 'raw_format',
      '3': 10,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.PlanRawFormat',
      '10': 'rawFormat'
    },
  ],
  '8': [
    {'1': '_planning_ms'},
    {'1': '_execution_ms'},
  ],
};

/// Descriptor for `Plan`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List planDescriptor = $convert.base64Decode(
    'CgRQbGFuEikKBHJvb3QYASABKAsyFS5xdWVyYXZ1ZS52MS5QbGFuTm9kZVIEcm9vdBIsCgRtb2'
    'RlGAIgASgOMhgucXVlcmF2dWUudjEuRXhwbGFpbk1vZGVSBG1vZGUSJAoLcGxhbm5pbmdfbXMY'
    'AyABKAFIAFIKcGxhbm5pbmdNc4gBARImCgxleGVjdXRpb25fbXMYBCABKAFIAVILZXhlY3V0aW'
    '9uTXOIAQESMQoIcmVqZWN0ZWQYBSADKAsyFS5xdWVyYXZ1ZS52MS5QbGFuTm9kZVIIcmVqZWN0'
    'ZWQSLgoGc2hhcmRzGAYgAygLMhYucXVlcmF2dWUudjEuU2hhcmRQbGFuUgZzaGFyZHMSNAoIZm'
    'luZGluZ3MYByADKAsyGC5xdWVyYXZ1ZS52MS5QbGFuRmluZGluZ1IIZmluZGluZ3MSGgoId2Fy'
    'bmluZ3MYCCADKAlSCHdhcm5pbmdzEhAKA3JhdxgJIAEoCVIDcmF3EjkKCnJhd19mb3JtYXQYCi'
    'ABKA4yGi5xdWVyYXZ1ZS52MS5QbGFuUmF3Rm9ybWF0UglyYXdGb3JtYXRCDgoMX3BsYW5uaW5n'
    'X21zQg8KDV9leGVjdXRpb25fbXM=');
