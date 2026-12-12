// This is a generated file - do not edit.
//
// Generated from queravue/v1/dashboard.proto.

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

@$core.Deprecated('Use dashboardErrorKindDescriptor instead')
const DashboardErrorKind$json = {
  '1': 'DashboardErrorKind',
  '2': [
    {'1': 'DASHBOARD_ERROR_KIND_UNSPECIFIED', '2': 0},
    {'1': 'DASHBOARD_ERROR_KIND_NOT_READ_ONLY', '2': 1},
    {'1': 'DASHBOARD_ERROR_KIND_TOO_LARGE', '2': 2},
    {'1': 'DASHBOARD_ERROR_KIND_CONFLICT', '2': 3},
    {'1': 'DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE', '2': 4},
    {'1': 'DASHBOARD_ERROR_KIND_CONNECTION_NOT_FOUND', '2': 5},
    {'1': 'DASHBOARD_ERROR_KIND_UNSUPPORTED_VERSION', '2': 6},
    {'1': 'DASHBOARD_ERROR_KIND_INVALID', '2': 7},
    {'1': 'DASHBOARD_ERROR_KIND_NOT_FOUND', '2': 8},
    {'1': 'DASHBOARD_ERROR_KIND_TIMEOUT', '2': 9},
    {'1': 'DASHBOARD_ERROR_KIND_QUERY_FAILED', '2': 10},
    {'1': 'DASHBOARD_ERROR_KIND_READ_ONLY_UNAVAILABLE', '2': 11},
  ],
};

/// Descriptor for `DashboardErrorKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List dashboardErrorKindDescriptor = $convert.base64Decode(
    'ChJEYXNoYm9hcmRFcnJvcktpbmQSJAogREFTSEJPQVJEX0VSUk9SX0tJTkRfVU5TUEVDSUZJRU'
    'QQABImCiJEQVNIQk9BUkRfRVJST1JfS0lORF9OT1RfUkVBRF9PTkxZEAESIgoeREFTSEJPQVJE'
    'X0VSUk9SX0tJTkRfVE9PX0xBUkdFEAISIQodREFTSEJPQVJEX0VSUk9SX0tJTkRfQ09ORkxJQ1'
    'QQAxIrCidEQVNIQk9BUkRfRVJST1JfS0lORF9VTlNVUFBPUlRFRF9FTkdJTkUQBBItCilEQVNI'
    'Qk9BUkRfRVJST1JfS0lORF9DT05ORUNUSU9OX05PVF9GT1VORBAFEiwKKERBU0hCT0FSRF9FUl'
    'JPUl9LSU5EX1VOU1VQUE9SVEVEX1ZFUlNJT04QBhIgChxEQVNIQk9BUkRfRVJST1JfS0lORF9J'
    'TlZBTElEEAcSIgoeREFTSEJPQVJEX0VSUk9SX0tJTkRfTk9UX0ZPVU5EEAgSIAocREFTSEJPQV'
    'JEX0VSUk9SX0tJTkRfVElNRU9VVBAJEiUKIURBU0hCT0FSRF9FUlJPUl9LSU5EX1FVRVJZX0ZB'
    'SUxFRBAKEi4KKkRBU0hCT0FSRF9FUlJPUl9LSU5EX1JFQURfT05MWV9VTkFWQUlMQUJMRRAL');

@$core.Deprecated('Use barOrientationDescriptor instead')
const BarOrientation$json = {
  '1': 'BarOrientation',
  '2': [
    {'1': 'BAR_ORIENTATION_UNSPECIFIED', '2': 0},
    {'1': 'BAR_ORIENTATION_VERTICAL', '2': 1},
    {'1': 'BAR_ORIENTATION_HORIZONTAL', '2': 2},
  ],
};

/// Descriptor for `BarOrientation`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List barOrientationDescriptor = $convert.base64Decode(
    'Cg5CYXJPcmllbnRhdGlvbhIfChtCQVJfT1JJRU5UQVRJT05fVU5TUEVDSUZJRUQQABIcChhCQV'
    'JfT1JJRU5UQVRJT05fVkVSVElDQUwQARIeChpCQVJfT1JJRU5UQVRJT05fSE9SSVpPTlRBTBAC');

@$core.Deprecated('Use barModeDescriptor instead')
const BarMode$json = {
  '1': 'BarMode',
  '2': [
    {'1': 'BAR_MODE_UNSPECIFIED', '2': 0},
    {'1': 'BAR_MODE_GROUPED', '2': 1},
    {'1': 'BAR_MODE_STACKED', '2': 2},
  ],
};

/// Descriptor for `BarMode`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List barModeDescriptor = $convert.base64Decode(
    'CgdCYXJNb2RlEhgKFEJBUl9NT0RFX1VOU1BFQ0lGSUVEEAASFAoQQkFSX01PREVfR1JPVVBFRB'
    'ABEhQKEEJBUl9NT0RFX1NUQUNLRUQQAg==');

@$core.Deprecated('Use thresholdToneDescriptor instead')
const ThresholdTone$json = {
  '1': 'ThresholdTone',
  '2': [
    {'1': 'THRESHOLD_TONE_UNSPECIFIED', '2': 0},
    {'1': 'THRESHOLD_TONE_POSITIVE', '2': 1},
    {'1': 'THRESHOLD_TONE_WARNING', '2': 2},
    {'1': 'THRESHOLD_TONE_CRITICAL', '2': 3},
  ],
};

/// Descriptor for `ThresholdTone`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List thresholdToneDescriptor = $convert.base64Decode(
    'Cg1UaHJlc2hvbGRUb25lEh4KGlRIUkVTSE9MRF9UT05FX1VOU1BFQ0lGSUVEEAASGwoXVEhSRV'
    'NIT0xEX1RPTkVfUE9TSVRJVkUQARIaChZUSFJFU0hPTERfVE9ORV9XQVJOSU5HEAISGwoXVEhS'
    'RVNIT0xEX1RPTkVfQ1JJVElDQUwQAw==');

@$core.Deprecated('Use dashboardErrorDescriptor instead')
const DashboardError$json = {
  '1': 'DashboardError',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.DashboardErrorKind',
      '10': 'kind'
    },
    {'1': 'message', '3': 2, '4': 1, '5': 9, '10': 'message'},
    {'1': 'hint', '3': 3, '4': 1, '5': 9, '10': 'hint'},
    {'1': 'current_hash', '3': 4, '4': 1, '5': 9, '10': 'currentHash'},
  ],
};

/// Descriptor for `DashboardError`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List dashboardErrorDescriptor = $convert.base64Decode(
    'Cg5EYXNoYm9hcmRFcnJvchIzCgRraW5kGAEgASgOMh8ucXVlcmF2dWUudjEuRGFzaGJvYXJkRX'
    'Jyb3JLaW5kUgRraW5kEhgKB21lc3NhZ2UYAiABKAlSB21lc3NhZ2USEgoEaGludBgDIAEoCVIE'
    'aGludBIhCgxjdXJyZW50X2hhc2gYBCABKAlSC2N1cnJlbnRIYXNo');

@$core.Deprecated('Use dashboardDescriptor instead')
const Dashboard$json = {
  '1': 'Dashboard',
  '2': [
    {'1': 'format_version', '3': 1, '4': 1, '5': 13, '10': 'formatVersion'},
    {'1': 'title', '3': 2, '4': 1, '5': 9, '10': 'title'},
    {'1': 'description', '3': 3, '4': 1, '5': 9, '10': 'description'},
    {
      '1': 'refresh',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RefreshPolicy',
      '10': 'refresh'
    },
    {
      '1': 'tiles',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Tile',
      '10': 'tiles'
    },
  ],
};

/// Descriptor for `Dashboard`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List dashboardDescriptor = $convert.base64Decode(
    'CglEYXNoYm9hcmQSJQoOZm9ybWF0X3ZlcnNpb24YASABKA1SDWZvcm1hdFZlcnNpb24SFAoFdG'
    'l0bGUYAiABKAlSBXRpdGxlEiAKC2Rlc2NyaXB0aW9uGAMgASgJUgtkZXNjcmlwdGlvbhI0Cgdy'
    'ZWZyZXNoGAQgASgLMhoucXVlcmF2dWUudjEuUmVmcmVzaFBvbGljeVIHcmVmcmVzaBInCgV0aW'
    'xlcxgFIAMoCzIRLnF1ZXJhdnVlLnYxLlRpbGVSBXRpbGVz');

@$core.Deprecated('Use refreshPolicyDescriptor instead')
const RefreshPolicy$json = {
  '1': 'RefreshPolicy',
  '2': [
    {'1': 'interval_seconds', '3': 1, '4': 1, '5': 13, '10': 'intervalSeconds'},
  ],
};

/// Descriptor for `RefreshPolicy`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List refreshPolicyDescriptor = $convert.base64Decode(
    'Cg1SZWZyZXNoUG9saWN5EikKEGludGVydmFsX3NlY29uZHMYASABKA1SD2ludGVydmFsU2Vjb2'
    '5kcw==');

@$core.Deprecated('Use tileDescriptor instead')
const Tile$json = {
  '1': 'Tile',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'title', '3': 2, '4': 1, '5': 9, '10': 'title'},
    {
      '1': 'source',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TileSource',
      '10': 'source'
    },
    {
      '1': 'chart',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ChartSpec',
      '10': 'chart'
    },
    {
      '1': 'accumulate',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AccumulatePolicy',
      '10': 'accumulate'
    },
    {
      '1': 'refresh_override',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RefreshPolicy',
      '10': 'refreshOverride'
    },
    {
      '1': 'layout',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.Layout',
      '10': 'layout'
    },
  ],
};

/// Descriptor for `Tile`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tileDescriptor = $convert.base64Decode(
    'CgRUaWxlEg4KAmlkGAEgASgJUgJpZBIUCgV0aXRsZRgCIAEoCVIFdGl0bGUSLwoGc291cmNlGA'
    'MgASgLMhcucXVlcmF2dWUudjEuVGlsZVNvdXJjZVIGc291cmNlEiwKBWNoYXJ0GAQgASgLMhYu'
    'cXVlcmF2dWUudjEuQ2hhcnRTcGVjUgVjaGFydBI9CgphY2N1bXVsYXRlGAUgASgLMh0ucXVlcm'
    'F2dWUudjEuQWNjdW11bGF0ZVBvbGljeVIKYWNjdW11bGF0ZRJFChByZWZyZXNoX292ZXJyaWRl'
    'GAYgASgLMhoucXVlcmF2dWUudjEuUmVmcmVzaFBvbGljeVIPcmVmcmVzaE92ZXJyaWRlEisKBm'
    'xheW91dBgHIAEoCzITLnF1ZXJhdnVlLnYxLkxheW91dFIGbGF5b3V0');

@$core.Deprecated('Use tileSourceDescriptor instead')
const TileSource$json = {
  '1': 'TileSource',
  '2': [
    {'1': 'connection', '3': 1, '4': 1, '5': 9, '10': 'connection'},
    {
      '1': 'saved_query',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.SavedQueryRef',
      '9': 0,
      '10': 'savedQuery'
    },
    {
      '1': 'inline',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.InlineQuery',
      '9': 0,
      '10': 'inline'
    },
  ],
  '8': [
    {'1': 'query'},
  ],
};

/// Descriptor for `TileSource`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tileSourceDescriptor = $convert.base64Decode(
    'CgpUaWxlU291cmNlEh4KCmNvbm5lY3Rpb24YASABKAlSCmNvbm5lY3Rpb24SPQoLc2F2ZWRfcX'
    'VlcnkYAiABKAsyGi5xdWVyYXZ1ZS52MS5TYXZlZFF1ZXJ5UmVmSABSCnNhdmVkUXVlcnkSMgoG'
    'aW5saW5lGAMgASgLMhgucXVlcmF2dWUudjEuSW5saW5lUXVlcnlIAFIGaW5saW5lQgcKBXF1ZX'
    'J5');

@$core.Deprecated('Use savedQueryRefDescriptor instead')
const SavedQueryRef$json = {
  '1': 'SavedQueryRef',
  '2': [
    {'1': 'path', '3': 1, '4': 1, '5': 9, '10': 'path'},
  ],
};

/// Descriptor for `SavedQueryRef`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List savedQueryRefDescriptor =
    $convert.base64Decode('Cg1TYXZlZFF1ZXJ5UmVmEhIKBHBhdGgYASABKAlSBHBhdGg=');

@$core.Deprecated('Use inlineQueryDescriptor instead')
const InlineQuery$json = {
  '1': 'InlineQuery',
  '2': [
    {'1': 'sql', '3': 1, '4': 1, '5': 9, '10': 'sql'},
  ],
};

/// Descriptor for `InlineQuery`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List inlineQueryDescriptor =
    $convert.base64Decode('CgtJbmxpbmVRdWVyeRIQCgNzcWwYASABKAlSA3NxbA==');

@$core.Deprecated('Use accumulatePolicyDescriptor instead')
const AccumulatePolicy$json = {
  '1': 'AccumulatePolicy',
  '2': [
    {'1': 'enabled', '3': 1, '4': 1, '5': 8, '10': 'enabled'},
    {'1': 'max_points', '3': 2, '4': 1, '5': 13, '10': 'maxPoints'},
  ],
};

/// Descriptor for `AccumulatePolicy`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List accumulatePolicyDescriptor = $convert.base64Decode(
    'ChBBY2N1bXVsYXRlUG9saWN5EhgKB2VuYWJsZWQYASABKAhSB2VuYWJsZWQSHQoKbWF4X3BvaW'
    '50cxgCIAEoDVIJbWF4UG9pbnRz');

@$core.Deprecated('Use layoutDescriptor instead')
const Layout$json = {
  '1': 'Layout',
  '2': [
    {'1': 'x', '3': 1, '4': 1, '5': 13, '10': 'x'},
    {'1': 'y', '3': 2, '4': 1, '5': 13, '10': 'y'},
    {'1': 'w', '3': 3, '4': 1, '5': 13, '10': 'w'},
    {'1': 'h', '3': 4, '4': 1, '5': 13, '10': 'h'},
  ],
};

/// Descriptor for `Layout`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List layoutDescriptor = $convert.base64Decode(
    'CgZMYXlvdXQSDAoBeBgBIAEoDVIBeBIMCgF5GAIgASgNUgF5EgwKAXcYAyABKA1SAXcSDAoBaB'
    'gEIAEoDVIBaA==');

@$core.Deprecated('Use chartSpecDescriptor instead')
const ChartSpec$json = {
  '1': 'ChartSpec',
  '2': [
    {
      '1': 'line',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.LineChart',
      '9': 0,
      '10': 'line'
    },
    {
      '1': 'bar',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.BarChart',
      '9': 0,
      '10': 'bar'
    },
    {
      '1': 'pie',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PieChart',
      '9': 0,
      '10': 'pie'
    },
    {
      '1': 'kpi',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.KpiChart',
      '9': 0,
      '10': 'kpi'
    },
    {
      '1': 'table',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TableChart',
      '9': 0,
      '10': 'table'
    },
  ],
  '8': [
    {'1': 'kind'},
  ],
};

/// Descriptor for `ChartSpec`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List chartSpecDescriptor = $convert.base64Decode(
    'CglDaGFydFNwZWMSLAoEbGluZRgBIAEoCzIWLnF1ZXJhdnVlLnYxLkxpbmVDaGFydEgAUgRsaW'
    '5lEikKA2JhchgCIAEoCzIVLnF1ZXJhdnVlLnYxLkJhckNoYXJ0SABSA2JhchIpCgNwaWUYAyAB'
    'KAsyFS5xdWVyYXZ1ZS52MS5QaWVDaGFydEgAUgNwaWUSKQoDa3BpGAQgASgLMhUucXVlcmF2dW'
    'UudjEuS3BpQ2hhcnRIAFIDa3BpEi8KBXRhYmxlGAUgASgLMhcucXVlcmF2dWUudjEuVGFibGVD'
    'aGFydEgAUgV0YWJsZUIGCgRraW5k');

@$core.Deprecated('Use lineChartDescriptor instead')
const LineChart$json = {
  '1': 'LineChart',
  '2': [
    {'1': 'x_column', '3': 1, '4': 1, '5': 9, '10': 'xColumn'},
    {'1': 'y_columns', '3': 2, '4': 3, '5': 9, '10': 'yColumns'},
    {'1': 'series_column', '3': 3, '4': 1, '5': 9, '10': 'seriesColumn'},
    {'1': 'area', '3': 4, '4': 1, '5': 8, '10': 'area'},
  ],
};

/// Descriptor for `LineChart`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List lineChartDescriptor = $convert.base64Decode(
    'CglMaW5lQ2hhcnQSGQoIeF9jb2x1bW4YASABKAlSB3hDb2x1bW4SGwoJeV9jb2x1bW5zGAIgAy'
    'gJUgh5Q29sdW1ucxIjCg1zZXJpZXNfY29sdW1uGAMgASgJUgxzZXJpZXNDb2x1bW4SEgoEYXJl'
    'YRgEIAEoCFIEYXJlYQ==');

@$core.Deprecated('Use barChartDescriptor instead')
const BarChart$json = {
  '1': 'BarChart',
  '2': [
    {'1': 'category_column', '3': 1, '4': 1, '5': 9, '10': 'categoryColumn'},
    {'1': 'value_columns', '3': 2, '4': 3, '5': 9, '10': 'valueColumns'},
    {'1': 'series_column', '3': 3, '4': 1, '5': 9, '10': 'seriesColumn'},
    {
      '1': 'orientation',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.BarOrientation',
      '10': 'orientation'
    },
    {
      '1': 'mode',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.BarMode',
      '10': 'mode'
    },
  ],
};

/// Descriptor for `BarChart`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List barChartDescriptor = $convert.base64Decode(
    'CghCYXJDaGFydBInCg9jYXRlZ29yeV9jb2x1bW4YASABKAlSDmNhdGVnb3J5Q29sdW1uEiMKDX'
    'ZhbHVlX2NvbHVtbnMYAiADKAlSDHZhbHVlQ29sdW1ucxIjCg1zZXJpZXNfY29sdW1uGAMgASgJ'
    'UgxzZXJpZXNDb2x1bW4SPQoLb3JpZW50YXRpb24YBCABKA4yGy5xdWVyYXZ1ZS52MS5CYXJPcm'
    'llbnRhdGlvblILb3JpZW50YXRpb24SKAoEbW9kZRgFIAEoDjIULnF1ZXJhdnVlLnYxLkJhck1v'
    'ZGVSBG1vZGU=');

@$core.Deprecated('Use pieChartDescriptor instead')
const PieChart$json = {
  '1': 'PieChart',
  '2': [
    {'1': 'label_column', '3': 1, '4': 1, '5': 9, '10': 'labelColumn'},
    {'1': 'value_column', '3': 2, '4': 1, '5': 9, '10': 'valueColumn'},
    {'1': 'donut', '3': 3, '4': 1, '5': 8, '10': 'donut'},
  ],
};

/// Descriptor for `PieChart`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pieChartDescriptor = $convert.base64Decode(
    'CghQaWVDaGFydBIhCgxsYWJlbF9jb2x1bW4YASABKAlSC2xhYmVsQ29sdW1uEiEKDHZhbHVlX2'
    'NvbHVtbhgCIAEoCVILdmFsdWVDb2x1bW4SFAoFZG9udXQYAyABKAhSBWRvbnV0');

@$core.Deprecated('Use kpiThresholdDescriptor instead')
const KpiThreshold$json = {
  '1': 'KpiThreshold',
  '2': [
    {'1': 'at_least', '3': 1, '4': 1, '5': 1, '10': 'atLeast'},
    {
      '1': 'tone',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.ThresholdTone',
      '10': 'tone'
    },
  ],
};

/// Descriptor for `KpiThreshold`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List kpiThresholdDescriptor = $convert.base64Decode(
    'CgxLcGlUaHJlc2hvbGQSGQoIYXRfbGVhc3QYASABKAFSB2F0TGVhc3QSLgoEdG9uZRgCIAEoDj'
    'IaLnF1ZXJhdnVlLnYxLlRocmVzaG9sZFRvbmVSBHRvbmU=');

@$core.Deprecated('Use kpiChartDescriptor instead')
const KpiChart$json = {
  '1': 'KpiChart',
  '2': [
    {'1': 'value_column', '3': 1, '4': 1, '5': 9, '10': 'valueColumn'},
    {'1': 'unit', '3': 2, '4': 1, '5': 9, '10': 'unit'},
    {'1': 'show_delta', '3': 3, '4': 1, '5': 8, '10': 'showDelta'},
    {'1': 'show_sparkline', '3': 4, '4': 1, '5': 8, '10': 'showSparkline'},
    {
      '1': 'thresholds',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.KpiThreshold',
      '10': 'thresholds'
    },
  ],
};

/// Descriptor for `KpiChart`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List kpiChartDescriptor = $convert.base64Decode(
    'CghLcGlDaGFydBIhCgx2YWx1ZV9jb2x1bW4YASABKAlSC3ZhbHVlQ29sdW1uEhIKBHVuaXQYAi'
    'ABKAlSBHVuaXQSHQoKc2hvd19kZWx0YRgDIAEoCFIJc2hvd0RlbHRhEiUKDnNob3dfc3Bhcmts'
    'aW5lGAQgASgIUg1zaG93U3BhcmtsaW5lEjkKCnRocmVzaG9sZHMYBSADKAsyGS5xdWVyYXZ1ZS'
    '52MS5LcGlUaHJlc2hvbGRSCnRocmVzaG9sZHM=');

@$core.Deprecated('Use tableChartDescriptor instead')
const TableChart$json = {
  '1': 'TableChart',
  '2': [
    {'1': 'columns', '3': 1, '4': 3, '5': 9, '10': 'columns'},
  ],
};

/// Descriptor for `TableChart`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tableChartDescriptor = $convert
    .base64Decode('CgpUYWJsZUNoYXJ0EhgKB2NvbHVtbnMYASADKAlSB2NvbHVtbnM=');

@$core.Deprecated('Use chartDataDescriptor instead')
const ChartData$json = {
  '1': 'ChartData',
  '2': [
    {
      '1': 'columns',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Column',
      '10': 'columns'
    },
    {
      '1': 'rows',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Row',
      '10': 'rows'
    },
    {'1': 'truncated', '3': 3, '4': 1, '5': 8, '10': 'truncated'},
    {'1': 'row_count_seen', '3': 4, '4': 1, '5': 4, '10': 'rowCountSeen'},
    {'1': 'elapsed_ms', '3': 5, '4': 1, '5': 13, '10': 'elapsedMs'},
    {
      '1': 'executed_at',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'executedAt'
    },
  ],
};

/// Descriptor for `ChartData`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List chartDataDescriptor = $convert.base64Decode(
    'CglDaGFydERhdGESLQoHY29sdW1ucxgBIAMoCzITLnF1ZXJhdnVlLnYxLkNvbHVtblIHY29sdW'
    '1ucxIkCgRyb3dzGAIgAygLMhAucXVlcmF2dWUudjEuUm93UgRyb3dzEhwKCXRydW5jYXRlZBgD'
    'IAEoCFIJdHJ1bmNhdGVkEiQKDnJvd19jb3VudF9zZWVuGAQgASgEUgxyb3dDb3VudFNlZW4SHQ'
    'oKZWxhcHNlZF9tcxgFIAEoDVIJZWxhcHNlZE1zEjsKC2V4ZWN1dGVkX2F0GAYgASgLMhouZ29v'
    'Z2xlLnByb3RvYnVmLlRpbWVzdGFtcFIKZXhlY3V0ZWRBdA==');

@$core.Deprecated('Use loadDashboardRequestDescriptor instead')
const LoadDashboardRequest$json = {
  '1': 'LoadDashboardRequest',
  '2': [
    {'1': 'root_id', '3': 1, '4': 1, '5': 9, '10': 'rootId'},
    {'1': 'path', '3': 2, '4': 1, '5': 9, '10': 'path'},
  ],
};

/// Descriptor for `LoadDashboardRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List loadDashboardRequestDescriptor = $convert.base64Decode(
    'ChRMb2FkRGFzaGJvYXJkUmVxdWVzdBIXCgdyb290X2lkGAEgASgJUgZyb290SWQSEgoEcGF0aB'
    'gCIAEoCVIEcGF0aA==');

@$core.Deprecated('Use loadDashboardResponseDescriptor instead')
const LoadDashboardResponse$json = {
  '1': 'LoadDashboardResponse',
  '2': [
    {
      '1': 'dashboard',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.Dashboard',
      '10': 'dashboard'
    },
    {'1': 'hash', '3': 2, '4': 1, '5': 9, '10': 'hash'},
    {
      '1': 'mtime',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'mtime'
    },
    {'1': 'read_only', '3': 4, '4': 1, '5': 8, '10': 'readOnly'},
    {
      '1': 'error',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.DashboardError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `LoadDashboardResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List loadDashboardResponseDescriptor = $convert.base64Decode(
    'ChVMb2FkRGFzaGJvYXJkUmVzcG9uc2USNAoJZGFzaGJvYXJkGAEgASgLMhYucXVlcmF2dWUudj'
    'EuRGFzaGJvYXJkUglkYXNoYm9hcmQSEgoEaGFzaBgCIAEoCVIEaGFzaBIwCgVtdGltZRgDIAEo'
    'CzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSBW10aW1lEhsKCXJlYWRfb25seRgEIAEoCF'
    'IIcmVhZE9ubHkSMQoFZXJyb3IYBSABKAsyGy5xdWVyYXZ1ZS52MS5EYXNoYm9hcmRFcnJvclIF'
    'ZXJyb3I=');

@$core.Deprecated('Use saveDashboardRequestDescriptor instead')
const SaveDashboardRequest$json = {
  '1': 'SaveDashboardRequest',
  '2': [
    {'1': 'root_id', '3': 1, '4': 1, '5': 9, '10': 'rootId'},
    {'1': 'path', '3': 2, '4': 1, '5': 9, '10': 'path'},
    {
      '1': 'dashboard',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.Dashboard',
      '10': 'dashboard'
    },
    {'1': 'expected_hash', '3': 4, '4': 1, '5': 9, '10': 'expectedHash'},
    {'1': 'force', '3': 5, '4': 1, '5': 8, '10': 'force'},
  ],
};

/// Descriptor for `SaveDashboardRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List saveDashboardRequestDescriptor = $convert.base64Decode(
    'ChRTYXZlRGFzaGJvYXJkUmVxdWVzdBIXCgdyb290X2lkGAEgASgJUgZyb290SWQSEgoEcGF0aB'
    'gCIAEoCVIEcGF0aBI0CglkYXNoYm9hcmQYAyABKAsyFi5xdWVyYXZ1ZS52MS5EYXNoYm9hcmRS'
    'CWRhc2hib2FyZBIjCg1leHBlY3RlZF9oYXNoGAQgASgJUgxleHBlY3RlZEhhc2gSFAoFZm9yY2'
    'UYBSABKAhSBWZvcmNl');

@$core.Deprecated('Use saveDashboardResponseDescriptor instead')
const SaveDashboardResponse$json = {
  '1': 'SaveDashboardResponse',
  '2': [
    {'1': 'hash', '3': 1, '4': 1, '5': 9, '10': 'hash'},
    {
      '1': 'mtime',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'mtime'
    },
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.DashboardError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `SaveDashboardResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List saveDashboardResponseDescriptor = $convert.base64Decode(
    'ChVTYXZlRGFzaGJvYXJkUmVzcG9uc2USEgoEaGFzaBgBIAEoCVIEaGFzaBIwCgVtdGltZRgCIA'
    'EoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSBW10aW1lEjEKBWVycm9yGAMgASgLMhsu'
    'cXVlcmF2dWUudjEuRGFzaGJvYXJkRXJyb3JSBWVycm9y');

@$core.Deprecated('Use runTileRequestDescriptor instead')
const RunTileRequest$json = {
  '1': 'RunTileRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
    {'1': 'root_id', '3': 2, '4': 1, '5': 9, '10': 'rootId'},
    {
      '1': 'source',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TileSource',
      '10': 'source'
    },
    {'1': 'limit_rows', '3': 4, '4': 1, '5': 13, '10': 'limitRows'},
    {'1': 'timeout_ms', '3': 5, '4': 1, '5': 13, '10': 'timeoutMs'},
    {'1': 'tile_id', '3': 6, '4': 1, '5': 9, '10': 'tileId'},
  ],
};

/// Descriptor for `RunTileRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List runTileRequestDescriptor = $convert.base64Decode(
    'Cg5SdW5UaWxlUmVxdWVzdBIdCgpzZXNzaW9uX2lkGAEgASgJUglzZXNzaW9uSWQSFwoHcm9vdF'
    '9pZBgCIAEoCVIGcm9vdElkEi8KBnNvdXJjZRgDIAEoCzIXLnF1ZXJhdnVlLnYxLlRpbGVTb3Vy'
    'Y2VSBnNvdXJjZRIdCgpsaW1pdF9yb3dzGAQgASgNUglsaW1pdFJvd3MSHQoKdGltZW91dF9tcx'
    'gFIAEoDVIJdGltZW91dE1zEhcKB3RpbGVfaWQYBiABKAlSBnRpbGVJZA==');

@$core.Deprecated('Use runTileResponseDescriptor instead')
const RunTileResponse$json = {
  '1': 'RunTileResponse',
  '2': [
    {
      '1': 'data',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ChartData',
      '10': 'data'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.DashboardError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `RunTileResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List runTileResponseDescriptor = $convert.base64Decode(
    'Cg9SdW5UaWxlUmVzcG9uc2USKgoEZGF0YRgBIAEoCzIWLnF1ZXJhdnVlLnYxLkNoYXJ0RGF0YV'
    'IEZGF0YRIxCgVlcnJvchgCIAEoCzIbLnF1ZXJhdnVlLnYxLkRhc2hib2FyZEVycm9yUgVlcnJv'
    'cg==');

@$core.Deprecated('Use starterDescriptor instead')
const Starter$json = {
  '1': 'Starter',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'title', '3': 2, '4': 1, '5': 9, '10': 'title'},
    {'1': 'description', '3': 3, '4': 1, '5': 9, '10': 'description'},
    {'1': 'engines', '3': 4, '4': 3, '5': 9, '10': 'engines'},
  ],
};

/// Descriptor for `Starter`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List starterDescriptor = $convert.base64Decode(
    'CgdTdGFydGVyEg4KAmlkGAEgASgJUgJpZBIUCgV0aXRsZRgCIAEoCVIFdGl0bGUSIAoLZGVzY3'
    'JpcHRpb24YAyABKAlSC2Rlc2NyaXB0aW9uEhgKB2VuZ2luZXMYBCADKAlSB2VuZ2luZXM=');

@$core.Deprecated('Use listStartersRequestDescriptor instead')
const ListStartersRequest$json = {
  '1': 'ListStartersRequest',
};

/// Descriptor for `ListStartersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listStartersRequestDescriptor =
    $convert.base64Decode('ChNMaXN0U3RhcnRlcnNSZXF1ZXN0');

@$core.Deprecated('Use listStartersResponseDescriptor instead')
const ListStartersResponse$json = {
  '1': 'ListStartersResponse',
  '2': [
    {
      '1': 'starters',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Starter',
      '10': 'starters'
    },
  ],
};

/// Descriptor for `ListStartersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listStartersResponseDescriptor = $convert.base64Decode(
    'ChRMaXN0U3RhcnRlcnNSZXNwb25zZRIwCghzdGFydGVycxgBIAMoCzIULnF1ZXJhdnVlLnYxLl'
    'N0YXJ0ZXJSCHN0YXJ0ZXJz');

@$core.Deprecated('Use createFromStarterRequestDescriptor instead')
const CreateFromStarterRequest$json = {
  '1': 'CreateFromStarterRequest',
  '2': [
    {'1': 'starter_id', '3': 1, '4': 1, '5': 9, '10': 'starterId'},
    {'1': 'connection_id', '3': 2, '4': 1, '5': 9, '10': 'connectionId'},
    {'1': 'root_id', '3': 3, '4': 1, '5': 9, '10': 'rootId'},
    {'1': 'folder', '3': 4, '4': 1, '5': 9, '10': 'folder'},
  ],
};

/// Descriptor for `CreateFromStarterRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createFromStarterRequestDescriptor = $convert.base64Decode(
    'ChhDcmVhdGVGcm9tU3RhcnRlclJlcXVlc3QSHQoKc3RhcnRlcl9pZBgBIAEoCVIJc3RhcnRlck'
    'lkEiMKDWNvbm5lY3Rpb25faWQYAiABKAlSDGNvbm5lY3Rpb25JZBIXCgdyb290X2lkGAMgASgJ'
    'UgZyb290SWQSFgoGZm9sZGVyGAQgASgJUgZmb2xkZXI=');

@$core.Deprecated('Use createFromStarterResponseDescriptor instead')
const CreateFromStarterResponse$json = {
  '1': 'CreateFromStarterResponse',
  '2': [
    {'1': 'dashboard_path', '3': 1, '4': 1, '5': 9, '10': 'dashboardPath'},
    {'1': 'query_paths', '3': 2, '4': 3, '5': 9, '10': 'queryPaths'},
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.DashboardError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `CreateFromStarterResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createFromStarterResponseDescriptor = $convert.base64Decode(
    'ChlDcmVhdGVGcm9tU3RhcnRlclJlc3BvbnNlEiUKDmRhc2hib2FyZF9wYXRoGAEgASgJUg1kYX'
    'NoYm9hcmRQYXRoEh8KC3F1ZXJ5X3BhdGhzGAIgAygJUgpxdWVyeVBhdGhzEjEKBWVycm9yGAMg'
    'ASgLMhsucXVlcmF2dWUudjEuRGFzaGJvYXJkRXJyb3JSBWVycm9y');
