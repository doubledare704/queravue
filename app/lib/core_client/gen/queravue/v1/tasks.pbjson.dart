// This is a generated file - do not edit.
//
// Generated from queravue/v1/tasks.proto.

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

@$core.Deprecated('Use jobKindDescriptor instead')
const JobKind$json = {
  '1': 'JobKind',
  '2': [
    {'1': 'JOB_KIND_UNSPECIFIED', '2': 0},
    {'1': 'JOB_KIND_SCRIPT', '2': 1},
    {'1': 'JOB_KIND_EXPORT', '2': 2},
    {'1': 'JOB_KIND_IMPORT', '2': 3},
    {'1': 'JOB_KIND_COMPARE', '2': 4},
    {'1': 'JOB_KIND_SYNC', '2': 5},
  ],
};

/// Descriptor for `JobKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List jobKindDescriptor = $convert.base64Decode(
    'CgdKb2JLaW5kEhgKFEpPQl9LSU5EX1VOU1BFQ0lGSUVEEAASEwoPSk9CX0tJTkRfU0NSSVBUEA'
    'ESEwoPSk9CX0tJTkRfRVhQT1JUEAISEwoPSk9CX0tJTkRfSU1QT1JUEAMSFAoQSk9CX0tJTkRf'
    'Q09NUEFSRRAEEhEKDUpPQl9LSU5EX1NZTkMQBQ==');

@$core.Deprecated('Use overlapPolicyDescriptor instead')
const OverlapPolicy$json = {
  '1': 'OverlapPolicy',
  '2': [
    {'1': 'OVERLAP_POLICY_UNSPECIFIED', '2': 0},
    {'1': 'OVERLAP_POLICY_SKIP', '2': 1},
    {'1': 'OVERLAP_POLICY_QUEUE', '2': 2},
  ],
};

/// Descriptor for `OverlapPolicy`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List overlapPolicyDescriptor = $convert.base64Decode(
    'Cg1PdmVybGFwUG9saWN5Eh4KGk9WRVJMQVBfUE9MSUNZX1VOU1BFQ0lGSUVEEAASFwoTT1ZFUk'
    'xBUF9QT0xJQ1lfU0tJUBABEhgKFE9WRVJMQVBfUE9MSUNZX1FVRVVFEAI=');

@$core.Deprecated('Use catchUpPolicyDescriptor instead')
const CatchUpPolicy$json = {
  '1': 'CatchUpPolicy',
  '2': [
    {'1': 'CATCH_UP_POLICY_UNSPECIFIED', '2': 0},
    {'1': 'CATCH_UP_POLICY_SKIP', '2': 1},
    {'1': 'CATCH_UP_POLICY_RUN_ONCE', '2': 2},
  ],
};

/// Descriptor for `CatchUpPolicy`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List catchUpPolicyDescriptor = $convert.base64Decode(
    'Cg1DYXRjaFVwUG9saWN5Eh8KG0NBVENIX1VQX1BPTElDWV9VTlNQRUNJRklFRBAAEhgKFENBVE'
    'NIX1VQX1BPTElDWV9TS0lQEAESHAoYQ0FUQ0hfVVBfUE9MSUNZX1JVTl9PTkNFEAI=');

@$core.Deprecated('Use missingFilePolicyDescriptor instead')
const MissingFilePolicy$json = {
  '1': 'MissingFilePolicy',
  '2': [
    {'1': 'MISSING_FILE_POLICY_UNSPECIFIED', '2': 0},
    {'1': 'MISSING_FILE_POLICY_FAIL', '2': 1},
    {'1': 'MISSING_FILE_POLICY_SKIP', '2': 2},
  ],
};

/// Descriptor for `MissingFilePolicy`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List missingFilePolicyDescriptor = $convert.base64Decode(
    'ChFNaXNzaW5nRmlsZVBvbGljeRIjCh9NSVNTSU5HX0ZJTEVfUE9MSUNZX1VOU1BFQ0lGSUVEEA'
    'ASHAoYTUlTU0lOR19GSUxFX1BPTElDWV9GQUlMEAESHAoYTUlTU0lOR19GSUxFX1BPTElDWV9T'
    'S0lQEAI=');

@$core.Deprecated('Use runStatusDescriptor instead')
const RunStatus$json = {
  '1': 'RunStatus',
  '2': [
    {'1': 'RUN_STATUS_UNSPECIFIED', '2': 0},
    {'1': 'RUN_STATUS_QUEUED', '2': 1},
    {'1': 'RUN_STATUS_RUNNING', '2': 2},
    {'1': 'RUN_STATUS_SUCCEEDED', '2': 3},
    {'1': 'RUN_STATUS_FAILED', '2': 4},
    {'1': 'RUN_STATUS_CANCELED', '2': 5},
    {'1': 'RUN_STATUS_TIMED_OUT', '2': 6},
    {'1': 'RUN_STATUS_SKIPPED', '2': 7},
    {'1': 'RUN_STATUS_MISSED', '2': 8},
    {'1': 'RUN_STATUS_INTERRUPTED', '2': 9},
    {'1': 'RUN_STATUS_ABANDONED', '2': 10},
    {'1': 'RUN_STATUS_NEEDS_ATTENTION', '2': 11},
  ],
};

/// Descriptor for `RunStatus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List runStatusDescriptor = $convert.base64Decode(
    'CglSdW5TdGF0dXMSGgoWUlVOX1NUQVRVU19VTlNQRUNJRklFRBAAEhUKEVJVTl9TVEFUVVNfUV'
    'VFVUVEEAESFgoSUlVOX1NUQVRVU19SVU5OSU5HEAISGAoUUlVOX1NUQVRVU19TVUNDRUVERUQQ'
    'AxIVChFSVU5fU1RBVFVTX0ZBSUxFRBAEEhcKE1JVTl9TVEFUVVNfQ0FOQ0VMRUQQBRIYChRSVU'
    '5fU1RBVFVTX1RJTUVEX09VVBAGEhYKElJVTl9TVEFUVVNfU0tJUFBFRBAHEhUKEVJVTl9TVEFU'
    'VVNfTUlTU0VEEAgSGgoWUlVOX1NUQVRVU19JTlRFUlJVUFRFRBAJEhgKFFJVTl9TVEFUVVNfQU'
    'JBTkRPTkVEEAoSHgoaUlVOX1NUQVRVU19ORUVEU19BVFRFTlRJT04QCw==');

@$core.Deprecated('Use runTriggerKindDescriptor instead')
const RunTriggerKind$json = {
  '1': 'RunTriggerKind',
  '2': [
    {'1': 'RUN_TRIGGER_KIND_UNSPECIFIED', '2': 0},
    {'1': 'RUN_TRIGGER_KIND_CRON', '2': 1},
    {'1': 'RUN_TRIGGER_KIND_INTERVAL', '2': 2},
    {'1': 'RUN_TRIGGER_KIND_ONCE', '2': 3},
    {'1': 'RUN_TRIGGER_KIND_CATCH_UP', '2': 4},
    {'1': 'RUN_TRIGGER_KIND_MANUAL', '2': 5},
  ],
};

/// Descriptor for `RunTriggerKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List runTriggerKindDescriptor = $convert.base64Decode(
    'Cg5SdW5UcmlnZ2VyS2luZBIgChxSVU5fVFJJR0dFUl9LSU5EX1VOU1BFQ0lGSUVEEAASGQoVUl'
    'VOX1RSSUdHRVJfS0lORF9DUk9OEAESHQoZUlVOX1RSSUdHRVJfS0lORF9JTlRFUlZBTBACEhkK'
    'FVJVTl9UUklHR0VSX0tJTkRfT05DRRADEh0KGVJVTl9UUklHR0VSX0tJTkRfQ0FUQ0hfVVAQBB'
    'IbChdSVU5fVFJJR0dFUl9LSU5EX01BTlVBTBAF');

@$core.Deprecated('Use notifyEventDescriptor instead')
const NotifyEvent$json = {
  '1': 'NotifyEvent',
  '2': [
    {'1': 'NOTIFY_EVENT_UNSPECIFIED', '2': 0},
    {'1': 'NOTIFY_EVENT_FAILURE', '2': 1},
    {'1': 'NOTIFY_EVENT_SUCCESS', '2': 2},
    {'1': 'NOTIFY_EVENT_MISSED', '2': 3},
  ],
};

/// Descriptor for `NotifyEvent`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List notifyEventDescriptor = $convert.base64Decode(
    'CgtOb3RpZnlFdmVudBIcChhOT1RJRllfRVZFTlRfVU5TUEVDSUZJRUQQABIYChROT1RJRllfRV'
    'ZFTlRfRkFJTFVSRRABEhgKFE5PVElGWV9FVkVOVF9TVUNDRVNTEAISFwoTTk9USUZZX0VWRU5U'
    'X01JU1NFRBAD');

@$core.Deprecated('Use channelKindDescriptor instead')
const ChannelKind$json = {
  '1': 'ChannelKind',
  '2': [
    {'1': 'CHANNEL_KIND_UNSPECIFIED', '2': 0},
    {'1': 'CHANNEL_KIND_DESKTOP', '2': 1},
    {'1': 'CHANNEL_KIND_WEBHOOK', '2': 2},
    {'1': 'CHANNEL_KIND_SLACK', '2': 3},
  ],
};

/// Descriptor for `ChannelKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List channelKindDescriptor = $convert.base64Decode(
    'CgtDaGFubmVsS2luZBIcChhDSEFOTkVMX0tJTkRfVU5TUEVDSUZJRUQQABIYChRDSEFOTkVMX0'
    'tJTkRfREVTS1RPUBABEhgKFENIQU5ORUxfS0lORF9XRUJIT09LEAISFgoSQ0hBTk5FTF9LSU5E'
    'X1NMQUNLEAM=');

@$core.Deprecated('Use deliveryStatusDescriptor instead')
const DeliveryStatus$json = {
  '1': 'DeliveryStatus',
  '2': [
    {'1': 'DELIVERY_STATUS_UNSPECIFIED', '2': 0},
    {'1': 'DELIVERY_STATUS_PENDING', '2': 1},
    {'1': 'DELIVERY_STATUS_SENT', '2': 2},
    {'1': 'DELIVERY_STATUS_FAILED', '2': 3},
    {'1': 'DELIVERY_STATUS_SUPPRESSED', '2': 4},
  ],
};

/// Descriptor for `DeliveryStatus`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List deliveryStatusDescriptor = $convert.base64Decode(
    'Cg5EZWxpdmVyeVN0YXR1cxIfChtERUxJVkVSWV9TVEFUVVNfVU5TUEVDSUZJRUQQABIbChdERU'
    'xJVkVSWV9TVEFUVVNfUEVORElORxABEhgKFERFTElWRVJZX1NUQVRVU19TRU5UEAISGgoWREVM'
    'SVZFUllfU1RBVFVTX0ZBSUxFRBADEh4KGkRFTElWRVJZX1NUQVRVU19TVVBQUkVTU0VEEAQ=');

@$core.Deprecated('Use logLevelDescriptor instead')
const LogLevel$json = {
  '1': 'LogLevel',
  '2': [
    {'1': 'LOG_LEVEL_UNSPECIFIED', '2': 0},
    {'1': 'LOG_LEVEL_INFO', '2': 1},
    {'1': 'LOG_LEVEL_WARN', '2': 2},
    {'1': 'LOG_LEVEL_ERROR', '2': 3},
  ],
};

/// Descriptor for `LogLevel`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List logLevelDescriptor = $convert.base64Decode(
    'CghMb2dMZXZlbBIZChVMT0dfTEVWRUxfVU5TUEVDSUZJRUQQABISCg5MT0dfTEVWRUxfSU5GTx'
    'ABEhIKDkxPR19MRVZFTF9XQVJOEAISEwoPTE9HX0xFVkVMX0VSUk9SEAM=');

@$core.Deprecated('Use taskErrorKindDescriptor instead')
const TaskErrorKind$json = {
  '1': 'TaskErrorKind',
  '2': [
    {'1': 'TASK_ERROR_KIND_UNSPECIFIED', '2': 0},
    {'1': 'TASK_ERROR_KIND_CONFIRMATION_REQUIRED', '2': 1},
    {'1': 'TASK_ERROR_KIND_INVALID', '2': 2},
    {'1': 'TASK_ERROR_KIND_CONFLICT', '2': 3},
    {'1': 'TASK_ERROR_KIND_UNSUPPORTED', '2': 4},
    {'1': 'TASK_ERROR_KIND_SECRETS_LOCKED', '2': 5},
    {'1': 'TASK_ERROR_KIND_PATH_ESCAPES_ROOT', '2': 6},
    {'1': 'TASK_ERROR_KIND_AGENT_UNAVAILABLE', '2': 7},
    {'1': 'TASK_ERROR_KIND_NETWORK', '2': 8},
    {'1': 'TASK_ERROR_KIND_TUNNEL_LOST', '2': 9},
    {'1': 'TASK_ERROR_KIND_AUTH', '2': 10},
    {'1': 'TASK_ERROR_KIND_TIMEOUT', '2': 11},
    {'1': 'TASK_ERROR_KIND_CANCELED', '2': 12},
    {'1': 'TASK_ERROR_KIND_PARSE', '2': 13},
    {'1': 'TASK_ERROR_KIND_MAPPING', '2': 14},
    {'1': 'TASK_ERROR_KIND_CONSTRAINT', '2': 15},
    {'1': 'TASK_ERROR_KIND_SERVER', '2': 16},
    {'1': 'TASK_ERROR_KIND_SCRIPT_CHANGED', '2': 17},
    {'1': 'TASK_ERROR_KIND_WRITE_NOT_ALLOWED', '2': 18},
    {'1': 'TASK_ERROR_KIND_UNSUPPORTED_KIND', '2': 19},
    {'1': 'TASK_ERROR_KIND_SSH_AGENT_UNAVAILABLE', '2': 20},
    {'1': 'TASK_ERROR_KIND_SSH_HOST_KEY_UNKNOWN', '2': 21},
    {'1': 'TASK_ERROR_KIND_SSH_HOST_KEY_CHANGED', '2': 22},
    {'1': 'TASK_ERROR_KIND_FILE_MISSING', '2': 23},
    {'1': 'TASK_ERROR_KIND_INTERNAL', '2': 24},
  ],
};

/// Descriptor for `TaskErrorKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List taskErrorKindDescriptor = $convert.base64Decode(
    'Cg1UYXNrRXJyb3JLaW5kEh8KG1RBU0tfRVJST1JfS0lORF9VTlNQRUNJRklFRBAAEikKJVRBU0'
    'tfRVJST1JfS0lORF9DT05GSVJNQVRJT05fUkVRVUlSRUQQARIbChdUQVNLX0VSUk9SX0tJTkRf'
    'SU5WQUxJRBACEhwKGFRBU0tfRVJST1JfS0lORF9DT05GTElDVBADEh8KG1RBU0tfRVJST1JfS0'
    'lORF9VTlNVUFBPUlRFRBAEEiIKHlRBU0tfRVJST1JfS0lORF9TRUNSRVRTX0xPQ0tFRBAFEiUK'
    'IVRBU0tfRVJST1JfS0lORF9QQVRIX0VTQ0FQRVNfUk9PVBAGEiUKIVRBU0tfRVJST1JfS0lORF'
    '9BR0VOVF9VTkFWQUlMQUJMRRAHEhsKF1RBU0tfRVJST1JfS0lORF9ORVRXT1JLEAgSHwobVEFT'
    'S19FUlJPUl9LSU5EX1RVTk5FTF9MT1NUEAkSGAoUVEFTS19FUlJPUl9LSU5EX0FVVEgQChIbCh'
    'dUQVNLX0VSUk9SX0tJTkRfVElNRU9VVBALEhwKGFRBU0tfRVJST1JfS0lORF9DQU5DRUxFRBAM'
    'EhkKFVRBU0tfRVJST1JfS0lORF9QQVJTRRANEhsKF1RBU0tfRVJST1JfS0lORF9NQVBQSU5HEA'
    '4SHgoaVEFTS19FUlJPUl9LSU5EX0NPTlNUUkFJTlQQDxIaChZUQVNLX0VSUk9SX0tJTkRfU0VS'
    'VkVSEBASIgoeVEFTS19FUlJPUl9LSU5EX1NDUklQVF9DSEFOR0VEEBESJQohVEFTS19FUlJPUl'
    '9LSU5EX1dSSVRFX05PVF9BTExPV0VEEBISJAogVEFTS19FUlJPUl9LSU5EX1VOU1VQUE9SVEVE'
    'X0tJTkQQExIpCiVUQVNLX0VSUk9SX0tJTkRfU1NIX0FHRU5UX1VOQVZBSUxBQkxFEBQSKAokVE'
    'FTS19FUlJPUl9LSU5EX1NTSF9IT1NUX0tFWV9VTktOT1dOEBUSKAokVEFTS19FUlJPUl9LSU5E'
    'X1NTSF9IT1NUX0tFWV9DSEFOR0VEEBYSIAocVEFTS19FUlJPUl9LSU5EX0ZJTEVfTUlTU0lORx'
    'AXEhwKGFRBU0tfRVJST1JfS0lORF9JTlRFUk5BTBAY');

@$core.Deprecated('Use initialCopyModeDescriptor instead')
const InitialCopyMode$json = {
  '1': 'InitialCopyMode',
  '2': [
    {'1': 'INITIAL_COPY_MODE_UNSPECIFIED', '2': 0},
    {'1': 'INITIAL_COPY_MODE_COPY', '2': 1},
    {'1': 'INITIAL_COPY_MODE_RECONCILE', '2': 2},
    {'1': 'INITIAL_COPY_MODE_SKIP', '2': 3},
  ],
};

/// Descriptor for `InitialCopyMode`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List initialCopyModeDescriptor = $convert.base64Decode(
    'Cg9Jbml0aWFsQ29weU1vZGUSIQodSU5JVElBTF9DT1BZX01PREVfVU5TUEVDSUZJRUQQABIaCh'
    'ZJTklUSUFMX0NPUFlfTU9ERV9DT1BZEAESHwobSU5JVElBTF9DT1BZX01PREVfUkVDT05DSUxF'
    'EAISGgoWSU5JVElBTF9DT1BZX01PREVfU0tJUBAD');

@$core.Deprecated('Use taskErrorDescriptor instead')
const TaskError$json = {
  '1': 'TaskError',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.TaskErrorKind',
      '10': 'kind'
    },
    {'1': 'message', '3': 2, '4': 1, '5': 9, '10': 'message'},
    {'1': 'hint', '3': 3, '4': 1, '5': 9, '10': 'hint'},
  ],
};

/// Descriptor for `TaskError`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List taskErrorDescriptor = $convert.base64Decode(
    'CglUYXNrRXJyb3ISLgoEa2luZBgBIAEoDjIaLnF1ZXJhdnVlLnYxLlRhc2tFcnJvcktpbmRSBG'
    'tpbmQSGAoHbWVzc2FnZRgCIAEoCVIHbWVzc2FnZRISCgRoaW50GAMgASgJUgRoaW50');

@$core.Deprecated('Use triggerDescriptor instead')
const Trigger$json = {
  '1': 'Trigger',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'enabled', '3': 2, '4': 1, '5': 8, '10': 'enabled'},
    {
      '1': 'cron',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CronSchedule',
      '9': 0,
      '10': 'cron'
    },
    {
      '1': 'interval',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.IntervalSchedule',
      '9': 0,
      '10': 'interval'
    },
    {
      '1': 'once',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.OnceSchedule',
      '9': 0,
      '10': 'once'
    },
  ],
  '8': [
    {'1': 'schedule'},
  ],
};

/// Descriptor for `Trigger`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List triggerDescriptor = $convert.base64Decode(
    'CgdUcmlnZ2VyEg4KAmlkGAEgASgJUgJpZBIYCgdlbmFibGVkGAIgASgIUgdlbmFibGVkEi8KBG'
    'Nyb24YCiABKAsyGS5xdWVyYXZ1ZS52MS5Dcm9uU2NoZWR1bGVIAFIEY3JvbhI7CghpbnRlcnZh'
    'bBgLIAEoCzIdLnF1ZXJhdnVlLnYxLkludGVydmFsU2NoZWR1bGVIAFIIaW50ZXJ2YWwSLwoEb2'
    '5jZRgMIAEoCzIZLnF1ZXJhdnVlLnYxLk9uY2VTY2hlZHVsZUgAUgRvbmNlQgoKCHNjaGVkdWxl');

@$core.Deprecated('Use cronScheduleDescriptor instead')
const CronSchedule$json = {
  '1': 'CronSchedule',
  '2': [
    {'1': 'expression', '3': 1, '4': 1, '5': 9, '10': 'expression'},
    {'1': 'time_zone', '3': 2, '4': 1, '5': 9, '10': 'timeZone'},
  ],
};

/// Descriptor for `CronSchedule`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cronScheduleDescriptor = $convert.base64Decode(
    'CgxDcm9uU2NoZWR1bGUSHgoKZXhwcmVzc2lvbhgBIAEoCVIKZXhwcmVzc2lvbhIbCgl0aW1lX3'
    'pvbmUYAiABKAlSCHRpbWVab25l');

@$core.Deprecated('Use intervalScheduleDescriptor instead')
const IntervalSchedule$json = {
  '1': 'IntervalSchedule',
  '2': [
    {'1': 'every_seconds', '3': 1, '4': 1, '5': 13, '10': 'everySeconds'},
    {
      '1': 'anchor',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'anchor'
    },
  ],
};

/// Descriptor for `IntervalSchedule`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List intervalScheduleDescriptor = $convert.base64Decode(
    'ChBJbnRlcnZhbFNjaGVkdWxlEiMKDWV2ZXJ5X3NlY29uZHMYASABKA1SDGV2ZXJ5U2Vjb25kcx'
    'IyCgZhbmNob3IYAiABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgZhbmNob3I=');

@$core.Deprecated('Use onceScheduleDescriptor instead')
const OnceSchedule$json = {
  '1': 'OnceSchedule',
  '2': [
    {
      '1': 'at',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'at'
    },
  ],
};

/// Descriptor for `OnceSchedule`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List onceScheduleDescriptor = $convert.base64Decode(
    'CgxPbmNlU2NoZWR1bGUSKgoCYXQYASABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUg'
    'JhdA==');

@$core.Deprecated('Use retryPolicyDescriptor instead')
const RetryPolicy$json = {
  '1': 'RetryPolicy',
  '2': [
    {'1': 'max_attempts', '3': 1, '4': 1, '5': 13, '10': 'maxAttempts'},
    {
      '1': 'initial_backoff_seconds',
      '3': 2,
      '4': 1,
      '5': 13,
      '10': 'initialBackoffSeconds'
    },
    {'1': 'factor', '3': 3, '4': 1, '5': 1, '10': 'factor'},
    {
      '1': 'max_backoff_seconds',
      '3': 4,
      '4': 1,
      '5': 13,
      '10': 'maxBackoffSeconds'
    },
  ],
};

/// Descriptor for `RetryPolicy`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List retryPolicyDescriptor = $convert.base64Decode(
    'CgtSZXRyeVBvbGljeRIhCgxtYXhfYXR0ZW1wdHMYASABKA1SC21heEF0dGVtcHRzEjYKF2luaX'
    'RpYWxfYmFja29mZl9zZWNvbmRzGAIgASgNUhVpbml0aWFsQmFja29mZlNlY29uZHMSFgoGZmFj'
    'dG9yGAMgASgBUgZmYWN0b3ISLgoTbWF4X2JhY2tvZmZfc2Vjb25kcxgEIAEoDVIRbWF4QmFja2'
    '9mZlNlY29uZHM=');

@$core.Deprecated('Use jobPolicyDescriptor instead')
const JobPolicy$json = {
  '1': 'JobPolicy',
  '2': [
    {
      '1': 'overlap',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.OverlapPolicy',
      '10': 'overlap'
    },
    {'1': 'timeout_seconds', '3': 2, '4': 1, '5': 13, '10': 'timeoutSeconds'},
    {
      '1': 'retry',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RetryPolicy',
      '10': 'retry'
    },
    {
      '1': 'catch_up',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.CatchUpPolicy',
      '10': 'catchUp'
    },
    {
      '1': 'catch_up_window_seconds',
      '3': 5,
      '4': 1,
      '5': 13,
      '10': 'catchUpWindowSeconds'
    },
  ],
};

/// Descriptor for `JobPolicy`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List jobPolicyDescriptor = $convert.base64Decode(
    'CglKb2JQb2xpY3kSNAoHb3ZlcmxhcBgBIAEoDjIaLnF1ZXJhdnVlLnYxLk92ZXJsYXBQb2xpY3'
    'lSB292ZXJsYXASJwoPdGltZW91dF9zZWNvbmRzGAIgASgNUg50aW1lb3V0U2Vjb25kcxIuCgVy'
    'ZXRyeRgDIAEoCzIYLnF1ZXJhdnVlLnYxLlJldHJ5UG9saWN5UgVyZXRyeRI1CghjYXRjaF91cB'
    'gEIAEoDjIaLnF1ZXJhdnVlLnYxLkNhdGNoVXBQb2xpY3lSB2NhdGNoVXASNQoXY2F0Y2hfdXBf'
    'd2luZG93X3NlY29uZHMYBSABKA1SFGNhdGNoVXBXaW5kb3dTZWNvbmRz');

@$core.Deprecated('Use notifyRuleDescriptor instead')
const NotifyRule$json = {
  '1': 'NotifyRule',
  '2': [
    {'1': 'channel_id', '3': 1, '4': 1, '5': 9, '10': 'channelId'},
    {
      '1': 'events',
      '3': 2,
      '4': 3,
      '5': 14,
      '6': '.queravue.v1.NotifyEvent',
      '10': 'events'
    },
  ],
};

/// Descriptor for `NotifyRule`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List notifyRuleDescriptor = $convert.base64Decode(
    'CgpOb3RpZnlSdWxlEh0KCmNoYW5uZWxfaWQYASABKAlSCWNoYW5uZWxJZBIwCgZldmVudHMYAi'
    'ADKA4yGC5xdWVyYXZ1ZS52MS5Ob3RpZnlFdmVudFIGZXZlbnRz');

@$core.Deprecated('Use scriptSpecDescriptor instead')
const ScriptSpec$json = {
  '1': 'ScriptSpec',
  '2': [
    {
      '1': 'file',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.WorkspaceFileRef',
      '9': 0,
      '10': 'file'
    },
    {'1': 'inline_text', '3': 2, '4': 1, '5': 9, '9': 0, '10': 'inlineText'},
    {'1': 'allow_writes', '3': 3, '4': 1, '5': 8, '10': 'allowWrites'},
  ],
  '8': [
    {'1': 'source'},
  ],
};

/// Descriptor for `ScriptSpec`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List scriptSpecDescriptor = $convert.base64Decode(
    'CgpTY3JpcHRTcGVjEjMKBGZpbGUYASABKAsyHS5xdWVyYXZ1ZS52MS5Xb3Jrc3BhY2VGaWxlUm'
    'VmSABSBGZpbGUSIQoLaW5saW5lX3RleHQYAiABKAlIAFIKaW5saW5lVGV4dBIhCgxhbGxvd193'
    'cml0ZXMYAyABKAhSC2FsbG93V3JpdGVzQggKBnNvdXJjZQ==');

@$core.Deprecated('Use workspaceFileRefDescriptor instead')
const WorkspaceFileRef$json = {
  '1': 'WorkspaceFileRef',
  '2': [
    {'1': 'root_id', '3': 1, '4': 1, '5': 9, '10': 'rootId'},
    {'1': 'path', '3': 2, '4': 1, '5': 9, '10': 'path'},
  ],
};

/// Descriptor for `WorkspaceFileRef`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List workspaceFileRefDescriptor = $convert.base64Decode(
    'ChBXb3Jrc3BhY2VGaWxlUmVmEhcKB3Jvb3RfaWQYASABKAlSBnJvb3RJZBISCgRwYXRoGAIgAS'
    'gJUgRwYXRo');

@$core.Deprecated('Use exportSourceDescriptor instead')
const ExportSource$json = {
  '1': 'ExportSource',
  '2': [
    {
      '1': 'table',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ExportTableSource',
      '9': 0,
      '10': 'table'
    },
    {
      '1': 'collection',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ExportCollectionSource',
      '9': 0,
      '10': 'collection'
    },
    {
      '1': 'saved_query',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.WorkspaceFileRef',
      '9': 0,
      '10': 'savedQuery'
    },
  ],
  '8': [
    {'1': 'source'},
  ],
};

/// Descriptor for `ExportSource`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List exportSourceDescriptor = $convert.base64Decode(
    'CgxFeHBvcnRTb3VyY2USNgoFdGFibGUYASABKAsyHi5xdWVyYXZ1ZS52MS5FeHBvcnRUYWJsZV'
    'NvdXJjZUgAUgV0YWJsZRJFCgpjb2xsZWN0aW9uGAIgASgLMiMucXVlcmF2dWUudjEuRXhwb3J0'
    'Q29sbGVjdGlvblNvdXJjZUgAUgpjb2xsZWN0aW9uEkAKC3NhdmVkX3F1ZXJ5GAMgASgLMh0ucX'
    'VlcmF2dWUudjEuV29ya3NwYWNlRmlsZVJlZkgAUgpzYXZlZFF1ZXJ5QggKBnNvdXJjZQ==');

@$core.Deprecated('Use exportTableSourceDescriptor instead')
const ExportTableSource$json = {
  '1': 'ExportTableSource',
  '2': [
    {
      '1': 'table',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TableRef',
      '10': 'table'
    },
    {
      '1': 'filter',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TableFilter',
      '10': 'filter'
    },
    {
      '1': 'sort',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.SortClause',
      '10': 'sort'
    },
    {'1': 'columns', '3': 4, '4': 3, '5': 9, '10': 'columns'},
  ],
};

/// Descriptor for `ExportTableSource`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List exportTableSourceDescriptor = $convert.base64Decode(
    'ChFFeHBvcnRUYWJsZVNvdXJjZRIrCgV0YWJsZRgBIAEoCzIVLnF1ZXJhdnVlLnYxLlRhYmxlUm'
    'VmUgV0YWJsZRIwCgZmaWx0ZXIYAiABKAsyGC5xdWVyYXZ1ZS52MS5UYWJsZUZpbHRlclIGZmls'
    'dGVyEisKBHNvcnQYAyADKAsyFy5xdWVyYXZ1ZS52MS5Tb3J0Q2xhdXNlUgRzb3J0EhgKB2NvbH'
    'VtbnMYBCADKAlSB2NvbHVtbnM=');

@$core.Deprecated('Use exportCollectionSourceDescriptor instead')
const ExportCollectionSource$json = {
  '1': 'ExportCollectionSource',
  '2': [
    {
      '1': 'collection',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CollectionRef',
      '10': 'collection'
    },
    {'1': 'filter_ejson', '3': 2, '4': 1, '5': 9, '10': 'filterEjson'},
    {'1': 'projection_ejson', '3': 3, '4': 1, '5': 9, '10': 'projectionEjson'},
    {'1': 'sort_ejson', '3': 4, '4': 1, '5': 9, '10': 'sortEjson'},
    {'1': 'field_paths', '3': 5, '4': 3, '5': 9, '10': 'fieldPaths'},
  ],
};

/// Descriptor for `ExportCollectionSource`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List exportCollectionSourceDescriptor = $convert.base64Decode(
    'ChZFeHBvcnRDb2xsZWN0aW9uU291cmNlEjoKCmNvbGxlY3Rpb24YASABKAsyGi5xdWVyYXZ1ZS'
    '52MS5Db2xsZWN0aW9uUmVmUgpjb2xsZWN0aW9uEiEKDGZpbHRlcl9lanNvbhgCIAEoCVILZmls'
    'dGVyRWpzb24SKQoQcHJvamVjdGlvbl9lanNvbhgDIAEoCVIPcHJvamVjdGlvbkVqc29uEh0KCn'
    'NvcnRfZWpzb24YBCABKAlSCXNvcnRFanNvbhIfCgtmaWVsZF9wYXRocxgFIAMoCVIKZmllbGRQ'
    'YXRocw==');

@$core.Deprecated('Use exportSpecDescriptor instead')
const ExportSpec$json = {
  '1': 'ExportSpec',
  '2': [
    {
      '1': 'source',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ExportSource',
      '10': 'source'
    },
    {
      '1': 'options',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ExportOptions',
      '10': 'options'
    },
    {'1': 'output_root_id', '3': 3, '4': 1, '5': 9, '10': 'outputRootId'},
    {'1': 'name_template', '3': 4, '4': 1, '5': 9, '10': 'nameTemplate'},
    {'1': 'keep_last_n', '3': 5, '4': 1, '5': 13, '10': 'keepLastN'},
  ],
};

/// Descriptor for `ExportSpec`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List exportSpecDescriptor = $convert.base64Decode(
    'CgpFeHBvcnRTcGVjEjEKBnNvdXJjZRgBIAEoCzIZLnF1ZXJhdnVlLnYxLkV4cG9ydFNvdXJjZV'
    'IGc291cmNlEjQKB29wdGlvbnMYAiABKAsyGi5xdWVyYXZ1ZS52MS5FeHBvcnRPcHRpb25zUgdv'
    'cHRpb25zEiQKDm91dHB1dF9yb290X2lkGAMgASgJUgxvdXRwdXRSb290SWQSIwoNbmFtZV90ZW'
    '1wbGF0ZRgEIAEoCVIMbmFtZVRlbXBsYXRlEh4KC2tlZXBfbGFzdF9uGAUgASgNUglrZWVwTGFz'
    'dE4=');

@$core.Deprecated('Use importTargetDescriptor instead')
const ImportTarget$json = {
  '1': 'ImportTarget',
  '2': [
    {
      '1': 'existing_table',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TableRef',
      '9': 0,
      '10': 'existingTable'
    },
    {
      '1': 'new_table',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.NewTable',
      '9': 0,
      '10': 'newTable'
    },
    {
      '1': 'collection',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CollectionRef',
      '9': 0,
      '10': 'collection'
    },
  ],
  '8': [
    {'1': 'target'},
  ],
};

/// Descriptor for `ImportTarget`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List importTargetDescriptor = $convert.base64Decode(
    'CgxJbXBvcnRUYXJnZXQSPgoOZXhpc3RpbmdfdGFibGUYASABKAsyFS5xdWVyYXZ1ZS52MS5UYW'
    'JsZVJlZkgAUg1leGlzdGluZ1RhYmxlEjQKCW5ld190YWJsZRgCIAEoCzIVLnF1ZXJhdnVlLnYx'
    'Lk5ld1RhYmxlSABSCG5ld1RhYmxlEjwKCmNvbGxlY3Rpb24YAyABKAsyGi5xdWVyYXZ1ZS52MS'
    '5Db2xsZWN0aW9uUmVmSABSCmNvbGxlY3Rpb25CCAoGdGFyZ2V0');

@$core.Deprecated('Use importSpecDescriptor instead')
const ImportSpec$json = {
  '1': 'ImportSpec',
  '2': [
    {'1': 'input_root_id', '3': 1, '4': 1, '5': 9, '10': 'inputRootId'},
    {'1': 'path', '3': 2, '4': 1, '5': 9, '10': 'path'},
    {
      '1': 'format',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.TransferFormat',
      '10': 'format'
    },
    {
      '1': 'format_options',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TransferFormatOptions',
      '10': 'formatOptions'
    },
    {
      '1': 'target',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ImportTarget',
      '10': 'target'
    },
    {
      '1': 'mappings',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.ColumnMapping',
      '10': 'mappings'
    },
    {
      '1': 'error_policy',
      '3': 7,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.ImportErrorPolicy',
      '10': 'errorPolicy'
    },
    {'1': 'max_row_errors', '3': 8, '4': 1, '5': 13, '10': 'maxRowErrors'},
    {
      '1': 'missing_file',
      '3': 9,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.MissingFilePolicy',
      '10': 'missingFile'
    },
  ],
};

/// Descriptor for `ImportSpec`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List importSpecDescriptor = $convert.base64Decode(
    'CgpJbXBvcnRTcGVjEiIKDWlucHV0X3Jvb3RfaWQYASABKAlSC2lucHV0Um9vdElkEhIKBHBhdG'
    'gYAiABKAlSBHBhdGgSMwoGZm9ybWF0GAMgASgOMhsucXVlcmF2dWUudjEuVHJhbnNmZXJGb3Jt'
    'YXRSBmZvcm1hdBJJCg5mb3JtYXRfb3B0aW9ucxgEIAEoCzIiLnF1ZXJhdnVlLnYxLlRyYW5zZm'
    'VyRm9ybWF0T3B0aW9uc1INZm9ybWF0T3B0aW9ucxIxCgZ0YXJnZXQYBSABKAsyGS5xdWVyYXZ1'
    'ZS52MS5JbXBvcnRUYXJnZXRSBnRhcmdldBI2CghtYXBwaW5ncxgGIAMoCzIaLnF1ZXJhdnVlLn'
    'YxLkNvbHVtbk1hcHBpbmdSCG1hcHBpbmdzEkEKDGVycm9yX3BvbGljeRgHIAEoDjIeLnF1ZXJh'
    'dnVlLnYxLkltcG9ydEVycm9yUG9saWN5UgtlcnJvclBvbGljeRIkCg5tYXhfcm93X2Vycm9ycx'
    'gIIAEoDVIMbWF4Um93RXJyb3JzEkEKDG1pc3NpbmdfZmlsZRgJIAEoDjIeLnF1ZXJhdnVlLnYx'
    'Lk1pc3NpbmdGaWxlUG9saWN5UgttaXNzaW5nRmlsZQ==');

@$core.Deprecated('Use confirmationPinDescriptor instead')
const ConfirmationPin$json = {
  '1': 'ConfirmationPin',
  '2': [
    {'1': 'content_hash', '3': 1, '4': 1, '5': 9, '10': 'contentHash'},
    {
      '1': 'confirmed_at',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'confirmedAt'
    },
    {'1': 'classes', '3': 3, '4': 3, '5': 9, '10': 'classes'},
  ],
};

/// Descriptor for `ConfirmationPin`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List confirmationPinDescriptor = $convert.base64Decode(
    'Cg9Db25maXJtYXRpb25QaW4SIQoMY29udGVudF9oYXNoGAEgASgJUgtjb250ZW50SGFzaBI9Cg'
    'xjb25maXJtZWRfYXQYAiABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgtjb25maXJt'
    'ZWRBdBIYCgdjbGFzc2VzGAMgAygJUgdjbGFzc2Vz');

@$core.Deprecated('Use jobDescriptor instead')
const Job$json = {
  '1': 'Job',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'enabled', '3': 3, '4': 1, '5': 8, '10': 'enabled'},
    {'1': 'connection_id', '3': 4, '4': 1, '5': 9, '10': 'connectionId'},
    {
      '1': 'kind',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.JobKind',
      '10': 'kind'
    },
    {
      '1': 'triggers',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Trigger',
      '10': 'triggers'
    },
    {
      '1': 'policy',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.JobPolicy',
      '10': 'policy'
    },
    {
      '1': 'notify',
      '3': 8,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.NotifyRule',
      '10': 'notify'
    },
    {'1': 'version', '3': 9, '4': 1, '5': 4, '10': 'version'},
    {
      '1': 'created_at',
      '3': 14,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'createdAt'
    },
    {
      '1': 'updated_at',
      '3': 15,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'updatedAt'
    },
    {
      '1': 'pin',
      '3': 16,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ConfirmationPin',
      '10': 'pin'
    },
    {
      '1': 'definition_error',
      '3': 17,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskError',
      '10': 'definitionError'
    },
    {
      '1': 'script',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ScriptSpec',
      '9': 0,
      '10': 'script'
    },
    {
      '1': 'export',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ExportSpec',
      '9': 0,
      '10': 'export'
    },
    {
      '1': 'import',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ImportSpec',
      '9': 0,
      '10': 'import'
    },
    {
      '1': 'compare',
      '3': 19,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareSpec',
      '9': 0,
      '10': 'compare'
    },
    {
      '1': 'sync',
      '3': 18,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.SyncSpec',
      '9': 0,
      '10': 'sync'
    },
  ],
  '8': [
    {'1': 'spec'},
  ],
  '9': [
    {'1': 13, '2': 14},
  ],
};

/// Descriptor for `Job`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List jobDescriptor = $convert.base64Decode(
    'CgNKb2ISDgoCaWQYASABKAlSAmlkEhIKBG5hbWUYAiABKAlSBG5hbWUSGAoHZW5hYmxlZBgDIA'
    'EoCFIHZW5hYmxlZBIjCg1jb25uZWN0aW9uX2lkGAQgASgJUgxjb25uZWN0aW9uSWQSKAoEa2lu'
    'ZBgFIAEoDjIULnF1ZXJhdnVlLnYxLkpvYktpbmRSBGtpbmQSMAoIdHJpZ2dlcnMYBiADKAsyFC'
    '5xdWVyYXZ1ZS52MS5UcmlnZ2VyUgh0cmlnZ2VycxIuCgZwb2xpY3kYByABKAsyFi5xdWVyYXZ1'
    'ZS52MS5Kb2JQb2xpY3lSBnBvbGljeRIvCgZub3RpZnkYCCADKAsyFy5xdWVyYXZ1ZS52MS5Ob3'
    'RpZnlSdWxlUgZub3RpZnkSGAoHdmVyc2lvbhgJIAEoBFIHdmVyc2lvbhI5CgpjcmVhdGVkX2F0'
    'GA4gASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIJY3JlYXRlZEF0EjkKCnVwZGF0ZW'
    'RfYXQYDyABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgl1cGRhdGVkQXQSLgoDcGlu'
    'GBAgASgLMhwucXVlcmF2dWUudjEuQ29uZmlybWF0aW9uUGluUgNwaW4SQQoQZGVmaW5pdGlvbl'
    '9lcnJvchgRIAEoCzIWLnF1ZXJhdnVlLnYxLlRhc2tFcnJvclIPZGVmaW5pdGlvbkVycm9yEjEK'
    'BnNjcmlwdBgKIAEoCzIXLnF1ZXJhdnVlLnYxLlNjcmlwdFNwZWNIAFIGc2NyaXB0EjEKBmV4cG'
    '9ydBgLIAEoCzIXLnF1ZXJhdnVlLnYxLkV4cG9ydFNwZWNIAFIGZXhwb3J0EjEKBmltcG9ydBgM'
    'IAEoCzIXLnF1ZXJhdnVlLnYxLkltcG9ydFNwZWNIAFIGaW1wb3J0EjQKB2NvbXBhcmUYEyABKA'
    'syGC5xdWVyYXZ1ZS52MS5Db21wYXJlU3BlY0gAUgdjb21wYXJlEisKBHN5bmMYEiABKAsyFS5x'
    'dWVyYXZ1ZS52MS5TeW5jU3BlY0gAUgRzeW5jQgYKBHNwZWNKBAgNEA4=');

@$core.Deprecated('Use compareSpecDescriptor instead')
const CompareSpec$json = {
  '1': 'CompareSpec',
  '2': [
    {
      '1': 'source_connection_id',
      '3': 1,
      '4': 1,
      '5': 9,
      '10': 'sourceConnectionId'
    },
    {
      '1': 'target_connection_id',
      '3': 2,
      '4': 1,
      '5': 9,
      '10': 'targetConnectionId'
    },
    {'1': 'source_database', '3': 3, '4': 1, '5': 9, '10': 'sourceDatabase'},
    {'1': 'target_database', '3': 4, '4': 1, '5': 9, '10': 'targetDatabase'},
    {'1': 'schema', '3': 5, '4': 1, '5': 8, '10': 'schema'},
    {'1': 'data', '3': 6, '4': 1, '5': 8, '10': 'data'},
    {
      '1': 'pairs',
      '3': 7,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.TablePair',
      '10': 'pairs'
    },
    {'1': 'drift_threshold', '3': 8, '4': 1, '5': 4, '10': 'driftThreshold'},
    {'1': 'notify_on_drift', '3': 9, '4': 1, '5': 8, '10': 'notifyOnDrift'},
  ],
};

/// Descriptor for `CompareSpec`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List compareSpecDescriptor = $convert.base64Decode(
    'CgtDb21wYXJlU3BlYxIwChRzb3VyY2VfY29ubmVjdGlvbl9pZBgBIAEoCVISc291cmNlQ29ubm'
    'VjdGlvbklkEjAKFHRhcmdldF9jb25uZWN0aW9uX2lkGAIgASgJUhJ0YXJnZXRDb25uZWN0aW9u'
    'SWQSJwoPc291cmNlX2RhdGFiYXNlGAMgASgJUg5zb3VyY2VEYXRhYmFzZRInCg90YXJnZXRfZG'
    'F0YWJhc2UYBCABKAlSDnRhcmdldERhdGFiYXNlEhYKBnNjaGVtYRgFIAEoCFIGc2NoZW1hEhIK'
    'BGRhdGEYBiABKAhSBGRhdGESLAoFcGFpcnMYByADKAsyFi5xdWVyYXZ1ZS52MS5UYWJsZVBhaX'
    'JSBXBhaXJzEicKD2RyaWZ0X3RocmVzaG9sZBgIIAEoBFIOZHJpZnRUaHJlc2hvbGQSJgoPbm90'
    'aWZ5X29uX2RyaWZ0GAkgASgIUg1ub3RpZnlPbkRyaWZ0');

@$core.Deprecated('Use syncSpecDescriptor instead')
const SyncSpec$json = {
  '1': 'SyncSpec',
  '2': [
    {
      '1': 'source_connection_id',
      '3': 1,
      '4': 1,
      '5': 9,
      '10': 'sourceConnectionId'
    },
    {
      '1': 'target_connection_id',
      '3': 2,
      '4': 1,
      '5': 9,
      '10': 'targetConnectionId'
    },
    {
      '1': 'tables',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.TablePair',
      '10': 'tables'
    },
    {
      '1': 'initial_copy',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.InitialCopyMode',
      '10': 'initialCopy'
    },
    {
      '1': 'retained_bytes_limit',
      '3': 5,
      '4': 1,
      '5': 4,
      '10': 'retainedBytesLimit'
    },
    {'1': 'replay_deletes', '3': 6, '4': 1, '5': 8, '10': 'replayDeletes'},
    {'1': 'source_handle', '3': 7, '4': 1, '5': 9, '10': 'sourceHandle'},
    {
      '1': 'allow_unbounded_wal',
      '3': 8,
      '4': 1,
      '5': 8,
      '10': 'allowUnboundedWal'
    },
    {
      '1': 'lag_limit_seconds',
      '3': 9,
      '4': 1,
      '5': 13,
      '10': 'lagLimitSeconds'
    },
  ],
};

/// Descriptor for `SyncSpec`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List syncSpecDescriptor = $convert.base64Decode(
    'CghTeW5jU3BlYxIwChRzb3VyY2VfY29ubmVjdGlvbl9pZBgBIAEoCVISc291cmNlQ29ubmVjdG'
    'lvbklkEjAKFHRhcmdldF9jb25uZWN0aW9uX2lkGAIgASgJUhJ0YXJnZXRDb25uZWN0aW9uSWQS'
    'LgoGdGFibGVzGAMgAygLMhYucXVlcmF2dWUudjEuVGFibGVQYWlyUgZ0YWJsZXMSPwoMaW5pdG'
    'lhbF9jb3B5GAQgASgOMhwucXVlcmF2dWUudjEuSW5pdGlhbENvcHlNb2RlUgtpbml0aWFsQ29w'
    'eRIwChRyZXRhaW5lZF9ieXRlc19saW1pdBgFIAEoBFIScmV0YWluZWRCeXRlc0xpbWl0EiUKDn'
    'JlcGxheV9kZWxldGVzGAYgASgIUg1yZXBsYXlEZWxldGVzEiMKDXNvdXJjZV9oYW5kbGUYByAB'
    'KAlSDHNvdXJjZUhhbmRsZRIuChNhbGxvd191bmJvdW5kZWRfd2FsGAggASgIUhFhbGxvd1VuYm'
    '91bmRlZFdhbBIqChFsYWdfbGltaXRfc2Vjb25kcxgJIAEoDVIPbGFnTGltaXRTZWNvbmRz');

@$core.Deprecated('Use runSummaryDescriptor instead')
const RunSummary$json = {
  '1': 'RunSummary',
  '2': [
    {'1': 'rows', '3': 1, '4': 1, '5': 4, '10': 'rows'},
    {'1': 'bytes', '3': 2, '4': 1, '5': 4, '10': 'bytes'},
    {'1': 'statements', '3': 3, '4': 1, '5': 13, '10': 'statements'},
    {'1': 'output_path', '3': 4, '4': 1, '5': 9, '10': 'outputPath'},
    {'1': 'rows_skipped', '3': 5, '4': 1, '5': 4, '10': 'rowsSkipped'},
  ],
};

/// Descriptor for `RunSummary`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List runSummaryDescriptor = $convert.base64Decode(
    'CgpSdW5TdW1tYXJ5EhIKBHJvd3MYASABKARSBHJvd3MSFAoFYnl0ZXMYAiABKARSBWJ5dGVzEh'
    '4KCnN0YXRlbWVudHMYAyABKA1SCnN0YXRlbWVudHMSHwoLb3V0cHV0X3BhdGgYBCABKAlSCm91'
    'dHB1dFBhdGgSIQoMcm93c19za2lwcGVkGAUgASgEUgtyb3dzU2tpcHBlZA==');

@$core.Deprecated('Use notificationDeliveryDescriptor instead')
const NotificationDelivery$json = {
  '1': 'NotificationDelivery',
  '2': [
    {'1': 'channel_id', '3': 1, '4': 1, '5': 9, '10': 'channelId'},
    {'1': 'channel_name', '3': 2, '4': 1, '5': 9, '10': 'channelName'},
    {
      '1': 'status',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.DeliveryStatus',
      '10': 'status'
    },
    {'1': 'attempts', '3': 4, '4': 1, '5': 13, '10': 'attempts'},
    {'1': 'last_http_status', '3': 5, '4': 1, '5': 13, '10': 'lastHttpStatus'},
    {
      '1': 'last_attempt_at',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'lastAttemptAt'
    },
  ],
};

/// Descriptor for `NotificationDelivery`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List notificationDeliveryDescriptor = $convert.base64Decode(
    'ChROb3RpZmljYXRpb25EZWxpdmVyeRIdCgpjaGFubmVsX2lkGAEgASgJUgljaGFubmVsSWQSIQ'
    'oMY2hhbm5lbF9uYW1lGAIgASgJUgtjaGFubmVsTmFtZRIzCgZzdGF0dXMYAyABKA4yGy5xdWVy'
    'YXZ1ZS52MS5EZWxpdmVyeVN0YXR1c1IGc3RhdHVzEhoKCGF0dGVtcHRzGAQgASgNUghhdHRlbX'
    'B0cxIoChBsYXN0X2h0dHBfc3RhdHVzGAUgASgNUg5sYXN0SHR0cFN0YXR1cxJCCg9sYXN0X2F0'
    'dGVtcHRfYXQYBiABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUg1sYXN0QXR0ZW1wdE'
    'F0');

@$core.Deprecated('Use runDescriptor instead')
const Run$json = {
  '1': 'Run',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'job_id', '3': 2, '4': 1, '5': 9, '10': 'jobId'},
    {'1': 'job_name', '3': 3, '4': 1, '5': 9, '10': 'jobName'},
    {
      '1': 'kind',
      '3': 4,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.JobKind',
      '10': 'kind'
    },
    {
      '1': 'status',
      '3': 5,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.RunStatus',
      '10': 'status'
    },
    {'1': 'attempt', '3': 6, '4': 1, '5': 13, '10': 'attempt'},
    {
      '1': 'trigger_kind',
      '3': 7,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.RunTriggerKind',
      '10': 'triggerKind'
    },
    {
      '1': 'scheduled_at',
      '3': 8,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'scheduledAt'
    },
    {
      '1': 'started_at',
      '3': 9,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'startedAt'
    },
    {
      '1': 'finished_at',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'finishedAt'
    },
    {
      '1': 'summary',
      '3': 11,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RunSummary',
      '10': 'summary'
    },
    {
      '1': 'error',
      '3': 12,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskError',
      '10': 'error'
    },
    {
      '1': 'deliveries',
      '3': 13,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.NotificationDelivery',
      '10': 'deliveries'
    },
    {'1': 'reason', '3': 14, '4': 1, '5': 9, '10': 'reason'},
  ],
};

/// Descriptor for `Run`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List runDescriptor = $convert.base64Decode(
    'CgNSdW4SDgoCaWQYASABKAlSAmlkEhUKBmpvYl9pZBgCIAEoCVIFam9iSWQSGQoIam9iX25hbW'
    'UYAyABKAlSB2pvYk5hbWUSKAoEa2luZBgEIAEoDjIULnF1ZXJhdnVlLnYxLkpvYktpbmRSBGtp'
    'bmQSLgoGc3RhdHVzGAUgASgOMhYucXVlcmF2dWUudjEuUnVuU3RhdHVzUgZzdGF0dXMSGAoHYX'
    'R0ZW1wdBgGIAEoDVIHYXR0ZW1wdBI+Cgx0cmlnZ2VyX2tpbmQYByABKA4yGy5xdWVyYXZ1ZS52'
    'MS5SdW5UcmlnZ2VyS2luZFILdHJpZ2dlcktpbmQSPQoMc2NoZWR1bGVkX2F0GAggASgLMhouZ2'
    '9vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFILc2NoZWR1bGVkQXQSOQoKc3RhcnRlZF9hdBgJIAEo'
    'CzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSCXN0YXJ0ZWRBdBI7CgtmaW5pc2hlZF9hdB'
    'gKIAEoCzIaLmdvb2dsZS5wcm90b2J1Zi5UaW1lc3RhbXBSCmZpbmlzaGVkQXQSMQoHc3VtbWFy'
    'eRgLIAEoCzIXLnF1ZXJhdnVlLnYxLlJ1blN1bW1hcnlSB3N1bW1hcnkSLAoFZXJyb3IYDCABKA'
    'syFi5xdWVyYXZ1ZS52MS5UYXNrRXJyb3JSBWVycm9yEkEKCmRlbGl2ZXJpZXMYDSADKAsyIS5x'
    'dWVyYXZ1ZS52MS5Ob3RpZmljYXRpb25EZWxpdmVyeVIKZGVsaXZlcmllcxIWCgZyZWFzb24YDi'
    'ABKAlSBnJlYXNvbg==');

@$core.Deprecated('Use logEntryDescriptor instead')
const LogEntry$json = {
  '1': 'LogEntry',
  '2': [
    {'1': 'seq', '3': 1, '4': 1, '5': 4, '10': 'seq'},
    {
      '1': 'time',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'time'
    },
    {
      '1': 'level',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.LogLevel',
      '10': 'level'
    },
    {'1': 'message', '3': 4, '4': 1, '5': 9, '10': 'message'},
  ],
};

/// Descriptor for `LogEntry`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List logEntryDescriptor = $convert.base64Decode(
    'CghMb2dFbnRyeRIQCgNzZXEYASABKARSA3NlcRIuCgR0aW1lGAIgASgLMhouZ29vZ2xlLnByb3'
    'RvYnVmLlRpbWVzdGFtcFIEdGltZRIrCgVsZXZlbBgDIAEoDjIVLnF1ZXJhdnVlLnYxLkxvZ0xl'
    'dmVsUgVsZXZlbBIYCgdtZXNzYWdlGAQgASgJUgdtZXNzYWdl');

@$core.Deprecated('Use channelDescriptor instead')
const Channel$json = {
  '1': 'Channel',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'kind',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.ChannelKind',
      '10': 'kind'
    },
    {
      '1': 'include_error_message',
      '3': 4,
      '4': 1,
      '5': 8,
      '10': 'includeErrorMessage'
    },
    {'1': 'has_url', '3': 5, '4': 1, '5': 8, '10': 'hasUrl'},
    {'1': 'has_headers', '3': 6, '4': 1, '5': 8, '10': 'hasHeaders'},
    {
      '1': 'has_signing_secret',
      '3': 7,
      '4': 1,
      '5': 8,
      '10': 'hasSigningSecret'
    },
  ],
};

/// Descriptor for `Channel`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List channelDescriptor = $convert.base64Decode(
    'CgdDaGFubmVsEg4KAmlkGAEgASgJUgJpZBISCgRuYW1lGAIgASgJUgRuYW1lEiwKBGtpbmQYAy'
    'ABKA4yGC5xdWVyYXZ1ZS52MS5DaGFubmVsS2luZFIEa2luZBIyChVpbmNsdWRlX2Vycm9yX21l'
    'c3NhZ2UYBCABKAhSE2luY2x1ZGVFcnJvck1lc3NhZ2USFwoHaGFzX3VybBgFIAEoCFIGaGFzVX'
    'JsEh8KC2hhc19oZWFkZXJzGAYgASgIUgpoYXNIZWFkZXJzEiwKEmhhc19zaWduaW5nX3NlY3Jl'
    'dBgHIAEoCFIQaGFzU2lnbmluZ1NlY3JldA==');

@$core.Deprecated('Use channelSecretsDescriptor instead')
const ChannelSecrets$json = {
  '1': 'ChannelSecrets',
  '2': [
    {'1': 'url', '3': 1, '4': 1, '5': 9, '10': 'url'},
    {
      '1': 'headers',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.ChannelSecrets.HeadersEntry',
      '10': 'headers'
    },
    {'1': 'signing_secret', '3': 3, '4': 1, '5': 9, '10': 'signingSecret'},
    {'1': 'clear', '3': 4, '4': 1, '5': 8, '10': 'clear'},
  ],
  '3': [ChannelSecrets_HeadersEntry$json],
};

@$core.Deprecated('Use channelSecretsDescriptor instead')
const ChannelSecrets_HeadersEntry$json = {
  '1': 'HeadersEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 9, '10': 'value'},
  ],
  '7': {'7': true},
};

/// Descriptor for `ChannelSecrets`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List channelSecretsDescriptor = $convert.base64Decode(
    'Cg5DaGFubmVsU2VjcmV0cxIQCgN1cmwYASABKAlSA3VybBJCCgdoZWFkZXJzGAIgAygLMigucX'
    'VlcmF2dWUudjEuQ2hhbm5lbFNlY3JldHMuSGVhZGVyc0VudHJ5UgdoZWFkZXJzEiUKDnNpZ25p'
    'bmdfc2VjcmV0GAMgASgJUg1zaWduaW5nU2VjcmV0EhQKBWNsZWFyGAQgASgIUgVjbGVhcho6Cg'
    'xIZWFkZXJzRW50cnkSEAoDa2V5GAEgASgJUgNrZXkSFAoFdmFsdWUYAiABKAlSBXZhbHVlOgI4'
    'AQ==');

@$core.Deprecated('Use outputRootDescriptor instead')
const OutputRoot$json = {
  '1': 'OutputRoot',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'path', '3': 3, '4': 1, '5': 9, '10': 'path'},
  ],
};

/// Descriptor for `OutputRoot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List outputRootDescriptor = $convert.base64Decode(
    'CgpPdXRwdXRSb290Eg4KAmlkGAEgASgJUgJpZBISCgRuYW1lGAIgASgJUgRuYW1lEhIKBHBhdG'
    'gYAyABKAlSBHBhdGg=');

@$core.Deprecated('Use taskLimitsDescriptor instead')
const TaskLimits$json = {
  '1': 'TaskLimits',
  '2': [
    {'1': 'max_triggers', '3': 1, '4': 1, '5': 13, '10': 'maxTriggers'},
    {
      '1': 'min_interval_seconds',
      '3': 2,
      '4': 1,
      '5': 13,
      '10': 'minIntervalSeconds'
    },
    {
      '1': 'max_concurrent_runs',
      '3': 3,
      '4': 1,
      '5': 13,
      '10': 'maxConcurrentRuns'
    },
    {
      '1': 'retained_runs_per_job',
      '3': 4,
      '4': 1,
      '5': 13,
      '10': 'retainedRunsPerJob'
    },
    {'1': 'retained_days', '3': 5, '4': 1, '5': 13, '10': 'retainedDays'},
    {'1': 'max_log_bytes', '3': 6, '4': 1, '5': 13, '10': 'maxLogBytes'},
  ],
};

/// Descriptor for `TaskLimits`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List taskLimitsDescriptor = $convert.base64Decode(
    'CgpUYXNrTGltaXRzEiEKDG1heF90cmlnZ2VycxgBIAEoDVILbWF4VHJpZ2dlcnMSMAoUbWluX2'
    'ludGVydmFsX3NlY29uZHMYAiABKA1SEm1pbkludGVydmFsU2Vjb25kcxIuChNtYXhfY29uY3Vy'
    'cmVudF9ydW5zGAMgASgNUhFtYXhDb25jdXJyZW50UnVucxIxChVyZXRhaW5lZF9ydW5zX3Blcl'
    '9qb2IYBCABKA1SEnJldGFpbmVkUnVuc1BlckpvYhIjCg1yZXRhaW5lZF9kYXlzGAUgASgNUgxy'
    'ZXRhaW5lZERheXMSIgoNbWF4X2xvZ19ieXRlcxgGIAEoDVILbWF4TG9nQnl0ZXM=');

@$core.Deprecated('Use getTaskCapabilitiesRequestDescriptor instead')
const GetTaskCapabilitiesRequest$json = {
  '1': 'GetTaskCapabilitiesRequest',
};

/// Descriptor for `GetTaskCapabilitiesRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getTaskCapabilitiesRequestDescriptor =
    $convert.base64Decode('ChpHZXRUYXNrQ2FwYWJpbGl0aWVzUmVxdWVzdA==');

@$core.Deprecated('Use getTaskCapabilitiesResponseDescriptor instead')
const GetTaskCapabilitiesResponse$json = {
  '1': 'GetTaskCapabilitiesResponse',
  '2': [
    {
      '1': 'job_kinds',
      '3': 1,
      '4': 3,
      '5': 14,
      '6': '.queravue.v1.JobKind',
      '10': 'jobKinds'
    },
    {
      '1': 'channel_kinds',
      '3': 2,
      '4': 3,
      '5': 14,
      '6': '.queravue.v1.ChannelKind',
      '10': 'channelKinds'
    },
    {
      '1': 'suggested_time_zone',
      '3': 3,
      '4': 1,
      '5': 9,
      '10': 'suggestedTimeZone'
    },
    {
      '1': 'limits',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskLimits',
      '10': 'limits'
    },
    {'1': 'agent_mode', '3': 5, '4': 1, '5': 8, '10': 'agentMode'},
  ],
};

/// Descriptor for `GetTaskCapabilitiesResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getTaskCapabilitiesResponseDescriptor = $convert.base64Decode(
    'ChtHZXRUYXNrQ2FwYWJpbGl0aWVzUmVzcG9uc2USMQoJam9iX2tpbmRzGAEgAygOMhQucXVlcm'
    'F2dWUudjEuSm9iS2luZFIIam9iS2luZHMSPQoNY2hhbm5lbF9raW5kcxgCIAMoDjIYLnF1ZXJh'
    'dnVlLnYxLkNoYW5uZWxLaW5kUgxjaGFubmVsS2luZHMSLgoTc3VnZ2VzdGVkX3RpbWVfem9uZR'
    'gDIAEoCVIRc3VnZ2VzdGVkVGltZVpvbmUSLwoGbGltaXRzGAQgASgLMhcucXVlcmF2dWUudjEu'
    'VGFza0xpbWl0c1IGbGltaXRzEh0KCmFnZW50X21vZGUYBSABKAhSCWFnZW50TW9kZQ==');

@$core.Deprecated('Use listJobsRequestDescriptor instead')
const ListJobsRequest$json = {
  '1': 'ListJobsRequest',
};

/// Descriptor for `ListJobsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listJobsRequestDescriptor =
    $convert.base64Decode('Cg9MaXN0Sm9ic1JlcXVlc3Q=');

@$core.Deprecated('Use listJobsResponseDescriptor instead')
const ListJobsResponse$json = {
  '1': 'ListJobsResponse',
  '2': [
    {
      '1': 'jobs',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Job',
      '10': 'jobs'
    },
  ],
};

/// Descriptor for `ListJobsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listJobsResponseDescriptor = $convert.base64Decode(
    'ChBMaXN0Sm9ic1Jlc3BvbnNlEiQKBGpvYnMYASADKAsyEC5xdWVyYXZ1ZS52MS5Kb2JSBGpvYn'
    'M=');

@$core.Deprecated('Use getJobRequestDescriptor instead')
const GetJobRequest$json = {
  '1': 'GetJobRequest',
  '2': [
    {'1': 'job_id', '3': 1, '4': 1, '5': 9, '10': 'jobId'},
  ],
};

/// Descriptor for `GetJobRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getJobRequestDescriptor = $convert
    .base64Decode('Cg1HZXRKb2JSZXF1ZXN0EhUKBmpvYl9pZBgBIAEoCVIFam9iSWQ=');

@$core.Deprecated('Use getJobResponseDescriptor instead')
const GetJobResponse$json = {
  '1': 'GetJobResponse',
  '2': [
    {'1': 'job', '3': 1, '4': 1, '5': 11, '6': '.queravue.v1.Job', '10': 'job'},
  ],
};

/// Descriptor for `GetJobResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getJobResponseDescriptor = $convert.base64Decode(
    'Cg5HZXRKb2JSZXNwb25zZRIiCgNqb2IYASABKAsyEC5xdWVyYXZ1ZS52MS5Kb2JSA2pvYg==');

@$core.Deprecated('Use createJobRequestDescriptor instead')
const CreateJobRequest$json = {
  '1': 'CreateJobRequest',
  '2': [
    {'1': 'job', '3': 1, '4': 1, '5': 11, '6': '.queravue.v1.Job', '10': 'job'},
    {'1': 'confirmed', '3': 2, '4': 1, '5': 8, '10': 'confirmed'},
  ],
};

/// Descriptor for `CreateJobRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createJobRequestDescriptor = $convert.base64Decode(
    'ChBDcmVhdGVKb2JSZXF1ZXN0EiIKA2pvYhgBIAEoCzIQLnF1ZXJhdnVlLnYxLkpvYlIDam9iEh'
    'wKCWNvbmZpcm1lZBgCIAEoCFIJY29uZmlybWVk');

@$core.Deprecated('Use createJobResponseDescriptor instead')
const CreateJobResponse$json = {
  '1': 'CreateJobResponse',
  '2': [
    {'1': 'job', '3': 1, '4': 1, '5': 11, '6': '.queravue.v1.Job', '10': 'job'},
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `CreateJobResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createJobResponseDescriptor = $convert.base64Decode(
    'ChFDcmVhdGVKb2JSZXNwb25zZRIiCgNqb2IYASABKAsyEC5xdWVyYXZ1ZS52MS5Kb2JSA2pvYh'
    'IsCgVlcnJvchgCIAEoCzIWLnF1ZXJhdnVlLnYxLlRhc2tFcnJvclIFZXJyb3I=');

@$core.Deprecated('Use updateJobRequestDescriptor instead')
const UpdateJobRequest$json = {
  '1': 'UpdateJobRequest',
  '2': [
    {'1': 'job', '3': 1, '4': 1, '5': 11, '6': '.queravue.v1.Job', '10': 'job'},
    {'1': 'expected_version', '3': 2, '4': 1, '5': 4, '10': 'expectedVersion'},
    {'1': 'confirmed', '3': 3, '4': 1, '5': 8, '10': 'confirmed'},
  ],
};

/// Descriptor for `UpdateJobRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateJobRequestDescriptor = $convert.base64Decode(
    'ChBVcGRhdGVKb2JSZXF1ZXN0EiIKA2pvYhgBIAEoCzIQLnF1ZXJhdnVlLnYxLkpvYlIDam9iEi'
    'kKEGV4cGVjdGVkX3ZlcnNpb24YAiABKARSD2V4cGVjdGVkVmVyc2lvbhIcCgljb25maXJtZWQY'
    'AyABKAhSCWNvbmZpcm1lZA==');

@$core.Deprecated('Use updateJobResponseDescriptor instead')
const UpdateJobResponse$json = {
  '1': 'UpdateJobResponse',
  '2': [
    {'1': 'job', '3': 1, '4': 1, '5': 11, '6': '.queravue.v1.Job', '10': 'job'},
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `UpdateJobResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List updateJobResponseDescriptor = $convert.base64Decode(
    'ChFVcGRhdGVKb2JSZXNwb25zZRIiCgNqb2IYASABKAsyEC5xdWVyYXZ1ZS52MS5Kb2JSA2pvYh'
    'IsCgVlcnJvchgCIAEoCzIWLnF1ZXJhdnVlLnYxLlRhc2tFcnJvclIFZXJyb3I=');

@$core.Deprecated('Use deleteJobRequestDescriptor instead')
const DeleteJobRequest$json = {
  '1': 'DeleteJobRequest',
  '2': [
    {'1': 'job_id', '3': 1, '4': 1, '5': 9, '10': 'jobId'},
  ],
};

/// Descriptor for `DeleteJobRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteJobRequestDescriptor = $convert
    .base64Decode('ChBEZWxldGVKb2JSZXF1ZXN0EhUKBmpvYl9pZBgBIAEoCVIFam9iSWQ=');

@$core.Deprecated('Use deleteJobResponseDescriptor instead')
const DeleteJobResponse$json = {
  '1': 'DeleteJobResponse',
};

/// Descriptor for `DeleteJobResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteJobResponseDescriptor =
    $convert.base64Decode('ChFEZWxldGVKb2JSZXNwb25zZQ==');

@$core.Deprecated('Use setJobEnabledRequestDescriptor instead')
const SetJobEnabledRequest$json = {
  '1': 'SetJobEnabledRequest',
  '2': [
    {'1': 'job_id', '3': 1, '4': 1, '5': 9, '10': 'jobId'},
    {'1': 'enabled', '3': 2, '4': 1, '5': 8, '10': 'enabled'},
    {'1': 'confirmed', '3': 3, '4': 1, '5': 8, '10': 'confirmed'},
  ],
};

/// Descriptor for `SetJobEnabledRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setJobEnabledRequestDescriptor = $convert.base64Decode(
    'ChRTZXRKb2JFbmFibGVkUmVxdWVzdBIVCgZqb2JfaWQYASABKAlSBWpvYklkEhgKB2VuYWJsZW'
    'QYAiABKAhSB2VuYWJsZWQSHAoJY29uZmlybWVkGAMgASgIUgljb25maXJtZWQ=');

@$core.Deprecated('Use setJobEnabledResponseDescriptor instead')
const SetJobEnabledResponse$json = {
  '1': 'SetJobEnabledResponse',
  '2': [
    {'1': 'job', '3': 1, '4': 1, '5': 11, '6': '.queravue.v1.Job', '10': 'job'},
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `SetJobEnabledResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setJobEnabledResponseDescriptor = $convert.base64Decode(
    'ChVTZXRKb2JFbmFibGVkUmVzcG9uc2USIgoDam9iGAEgASgLMhAucXVlcmF2dWUudjEuSm9iUg'
    'Nqb2ISLAoFZXJyb3IYAiABKAsyFi5xdWVyYXZ1ZS52MS5UYXNrRXJyb3JSBWVycm9y');

@$core.Deprecated('Use validateJobRequestDescriptor instead')
const ValidateJobRequest$json = {
  '1': 'ValidateJobRequest',
  '2': [
    {'1': 'job', '3': 1, '4': 1, '5': 11, '6': '.queravue.v1.Job', '10': 'job'},
  ],
};

/// Descriptor for `ValidateJobRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List validateJobRequestDescriptor = $convert.base64Decode(
    'ChJWYWxpZGF0ZUpvYlJlcXVlc3QSIgoDam9iGAEgASgLMhAucXVlcmF2dWUudjEuSm9iUgNqb2'
    'I=');

@$core.Deprecated('Use validateJobResponseDescriptor instead')
const ValidateJobResponse$json = {
  '1': 'ValidateJobResponse',
  '2': [
    {
      '1': 'errors',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.TaskError',
      '10': 'errors'
    },
    {'1': 'effects', '3': 2, '4': 3, '5': 9, '10': 'effects'},
    {
      '1': 'needs_confirmation',
      '3': 3,
      '4': 1,
      '5': 8,
      '10': 'needsConfirmation'
    },
    {'1': 'new_table_ddl', '3': 4, '4': 1, '5': 9, '10': 'newTableDdl'},
  ],
};

/// Descriptor for `ValidateJobResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List validateJobResponseDescriptor = $convert.base64Decode(
    'ChNWYWxpZGF0ZUpvYlJlc3BvbnNlEi4KBmVycm9ycxgBIAMoCzIWLnF1ZXJhdnVlLnYxLlRhc2'
    'tFcnJvclIGZXJyb3JzEhgKB2VmZmVjdHMYAiADKAlSB2VmZmVjdHMSLQoSbmVlZHNfY29uZmly'
    'bWF0aW9uGAMgASgIUhFuZWVkc0NvbmZpcm1hdGlvbhIiCg1uZXdfdGFibGVfZGRsGAQgASgJUg'
    'tuZXdUYWJsZURkbA==');

@$core.Deprecated('Use previewScheduleRequestDescriptor instead')
const PreviewScheduleRequest$json = {
  '1': 'PreviewScheduleRequest',
  '2': [
    {
      '1': 'triggers',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Trigger',
      '10': 'triggers'
    },
    {'1': 'count', '3': 2, '4': 1, '5': 13, '10': 'count'},
    {
      '1': 'from',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'from'
    },
  ],
};

/// Descriptor for `PreviewScheduleRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List previewScheduleRequestDescriptor = $convert.base64Decode(
    'ChZQcmV2aWV3U2NoZWR1bGVSZXF1ZXN0EjAKCHRyaWdnZXJzGAEgAygLMhQucXVlcmF2dWUudj'
    'EuVHJpZ2dlclIIdHJpZ2dlcnMSFAoFY291bnQYAiABKA1SBWNvdW50Ei4KBGZyb20YAyABKAsy'
    'Gi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgRmcm9t');

@$core.Deprecated('Use scheduleFireDescriptor instead')
const ScheduleFire$json = {
  '1': 'ScheduleFire',
  '2': [
    {'1': 'trigger_id', '3': 1, '4': 1, '5': 9, '10': 'triggerId'},
    {
      '1': 'at',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'at'
    },
    {
      '1': 'utc_offset_seconds',
      '3': 3,
      '4': 1,
      '5': 5,
      '10': 'utcOffsetSeconds'
    },
    {'1': 'local_text', '3': 4, '4': 1, '5': 9, '10': 'localText'},
  ],
};

/// Descriptor for `ScheduleFire`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List scheduleFireDescriptor = $convert.base64Decode(
    'CgxTY2hlZHVsZUZpcmUSHQoKdHJpZ2dlcl9pZBgBIAEoCVIJdHJpZ2dlcklkEioKAmF0GAIgAS'
    'gLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFICYXQSLAoSdXRjX29mZnNldF9zZWNvbmRz'
    'GAMgASgFUhB1dGNPZmZzZXRTZWNvbmRzEh0KCmxvY2FsX3RleHQYBCABKAlSCWxvY2FsVGV4dA'
    '==');

@$core.Deprecated('Use previewScheduleResponseDescriptor instead')
const PreviewScheduleResponse$json = {
  '1': 'PreviewScheduleResponse',
  '2': [
    {
      '1': 'fires',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.ScheduleFire',
      '10': 'fires'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskError',
      '10': 'error'
    },
    {'1': 'error_position', '3': 3, '4': 1, '5': 13, '10': 'errorPosition'},
  ],
};

/// Descriptor for `PreviewScheduleResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List previewScheduleResponseDescriptor = $convert.base64Decode(
    'ChdQcmV2aWV3U2NoZWR1bGVSZXNwb25zZRIvCgVmaXJlcxgBIAMoCzIZLnF1ZXJhdnVlLnYxLl'
    'NjaGVkdWxlRmlyZVIFZmlyZXMSLAoFZXJyb3IYAiABKAsyFi5xdWVyYXZ1ZS52MS5UYXNrRXJy'
    'b3JSBWVycm9yEiUKDmVycm9yX3Bvc2l0aW9uGAMgASgNUg1lcnJvclBvc2l0aW9u');

@$core.Deprecated('Use runJobNowRequestDescriptor instead')
const RunJobNowRequest$json = {
  '1': 'RunJobNowRequest',
  '2': [
    {'1': 'job_id', '3': 1, '4': 1, '5': 9, '10': 'jobId'},
    {'1': 'confirmed', '3': 2, '4': 1, '5': 8, '10': 'confirmed'},
  ],
};

/// Descriptor for `RunJobNowRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List runJobNowRequestDescriptor = $convert.base64Decode(
    'ChBSdW5Kb2JOb3dSZXF1ZXN0EhUKBmpvYl9pZBgBIAEoCVIFam9iSWQSHAoJY29uZmlybWVkGA'
    'IgASgIUgljb25maXJtZWQ=');

@$core.Deprecated('Use runJobNowResponseDescriptor instead')
const RunJobNowResponse$json = {
  '1': 'RunJobNowResponse',
  '2': [
    {'1': 'run_id', '3': 1, '4': 1, '5': 9, '10': 'runId'},
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `RunJobNowResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List runJobNowResponseDescriptor = $convert.base64Decode(
    'ChFSdW5Kb2JOb3dSZXNwb25zZRIVCgZydW5faWQYASABKAlSBXJ1bklkEiwKBWVycm9yGAIgAS'
    'gLMhYucXVlcmF2dWUudjEuVGFza0Vycm9yUgVlcnJvcg==');

@$core.Deprecated('Use cancelRunRequestDescriptor instead')
const CancelRunRequest$json = {
  '1': 'CancelRunRequest',
  '2': [
    {'1': 'run_id', '3': 1, '4': 1, '5': 9, '10': 'runId'},
  ],
};

/// Descriptor for `CancelRunRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cancelRunRequestDescriptor = $convert
    .base64Decode('ChBDYW5jZWxSdW5SZXF1ZXN0EhUKBnJ1bl9pZBgBIAEoCVIFcnVuSWQ=');

@$core.Deprecated('Use cancelRunResponseDescriptor instead')
const CancelRunResponse$json = {
  '1': 'CancelRunResponse',
};

/// Descriptor for `CancelRunResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List cancelRunResponseDescriptor =
    $convert.base64Decode('ChFDYW5jZWxSdW5SZXNwb25zZQ==');

@$core.Deprecated('Use listRunsRequestDescriptor instead')
const ListRunsRequest$json = {
  '1': 'ListRunsRequest',
  '2': [
    {'1': 'job_id', '3': 1, '4': 1, '5': 9, '10': 'jobId'},
    {
      '1': 'statuses',
      '3': 2,
      '4': 3,
      '5': 14,
      '6': '.queravue.v1.RunStatus',
      '10': 'statuses'
    },
    {'1': 'page_size', '3': 3, '4': 1, '5': 13, '10': 'pageSize'},
    {'1': 'page_token', '3': 4, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListRunsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listRunsRequestDescriptor = $convert.base64Decode(
    'Cg9MaXN0UnVuc1JlcXVlc3QSFQoGam9iX2lkGAEgASgJUgVqb2JJZBIyCghzdGF0dXNlcxgCIA'
    'MoDjIWLnF1ZXJhdnVlLnYxLlJ1blN0YXR1c1IIc3RhdHVzZXMSGwoJcGFnZV9zaXplGAMgASgN'
    'UghwYWdlU2l6ZRIdCgpwYWdlX3Rva2VuGAQgASgJUglwYWdlVG9rZW4=');

@$core.Deprecated('Use listRunsResponseDescriptor instead')
const ListRunsResponse$json = {
  '1': 'ListRunsResponse',
  '2': [
    {
      '1': 'runs',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Run',
      '10': 'runs'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
  ],
};

/// Descriptor for `ListRunsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listRunsResponseDescriptor = $convert.base64Decode(
    'ChBMaXN0UnVuc1Jlc3BvbnNlEiQKBHJ1bnMYASADKAsyEC5xdWVyYXZ1ZS52MS5SdW5SBHJ1bn'
    'MSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJUg1uZXh0UGFnZVRva2Vu');

@$core.Deprecated('Use getRunRequestDescriptor instead')
const GetRunRequest$json = {
  '1': 'GetRunRequest',
  '2': [
    {'1': 'run_id', '3': 1, '4': 1, '5': 9, '10': 'runId'},
  ],
};

/// Descriptor for `GetRunRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getRunRequestDescriptor = $convert
    .base64Decode('Cg1HZXRSdW5SZXF1ZXN0EhUKBnJ1bl9pZBgBIAEoCVIFcnVuSWQ=');

@$core.Deprecated('Use getRunResponseDescriptor instead')
const GetRunResponse$json = {
  '1': 'GetRunResponse',
  '2': [
    {'1': 'run', '3': 1, '4': 1, '5': 11, '6': '.queravue.v1.Run', '10': 'run'},
  ],
};

/// Descriptor for `GetRunResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getRunResponseDescriptor = $convert.base64Decode(
    'Cg5HZXRSdW5SZXNwb25zZRIiCgNydW4YASABKAsyEC5xdWVyYXZ1ZS52MS5SdW5SA3J1bg==');

@$core.Deprecated('Use streamRunLogsRequestDescriptor instead')
const StreamRunLogsRequest$json = {
  '1': 'StreamRunLogsRequest',
  '2': [
    {'1': 'run_id', '3': 1, '4': 1, '5': 9, '10': 'runId'},
    {'1': 'from_seq', '3': 2, '4': 1, '5': 4, '10': 'fromSeq'},
  ],
};

/// Descriptor for `StreamRunLogsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List streamRunLogsRequestDescriptor = $convert.base64Decode(
    'ChRTdHJlYW1SdW5Mb2dzUmVxdWVzdBIVCgZydW5faWQYASABKAlSBXJ1bklkEhkKCGZyb21fc2'
    'VxGAIgASgEUgdmcm9tU2Vx');

@$core.Deprecated('Use logGapDescriptor instead')
const LogGap$json = {
  '1': 'LogGap',
  '2': [
    {'1': 'omitted', '3': 1, '4': 1, '5': 4, '10': 'omitted'},
  ],
};

/// Descriptor for `LogGap`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List logGapDescriptor =
    $convert.base64Decode('CgZMb2dHYXASGAoHb21pdHRlZBgBIAEoBFIHb21pdHRlZA==');

@$core.Deprecated('Use streamRunLogsResponseDescriptor instead')
const StreamRunLogsResponse$json = {
  '1': 'StreamRunLogsResponse',
  '2': [
    {
      '1': 'entry',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.LogEntry',
      '9': 0,
      '10': 'entry'
    },
    {
      '1': 'gap',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.LogGap',
      '9': 0,
      '10': 'gap'
    },
  ],
  '8': [
    {'1': 'event'},
  ],
};

/// Descriptor for `StreamRunLogsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List streamRunLogsResponseDescriptor = $convert.base64Decode(
    'ChVTdHJlYW1SdW5Mb2dzUmVzcG9uc2USLQoFZW50cnkYASABKAsyFS5xdWVyYXZ1ZS52MS5Mb2'
    'dFbnRyeUgAUgVlbnRyeRInCgNnYXAYAiABKAsyEy5xdWVyYXZ1ZS52MS5Mb2dHYXBIAFIDZ2Fw'
    'QgcKBWV2ZW50');

@$core.Deprecated('Use watchTasksRequestDescriptor instead')
const WatchTasksRequest$json = {
  '1': 'WatchTasksRequest',
};

/// Descriptor for `WatchTasksRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List watchTasksRequestDescriptor =
    $convert.base64Decode('ChFXYXRjaFRhc2tzUmVxdWVzdA==');

@$core.Deprecated('Use taskSnapshotDescriptor instead')
const TaskSnapshot$json = {
  '1': 'TaskSnapshot',
  '2': [
    {
      '1': 'jobs',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Job',
      '10': 'jobs'
    },
    {
      '1': 'active_runs',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Run',
      '10': 'activeRuns'
    },
  ],
};

/// Descriptor for `TaskSnapshot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List taskSnapshotDescriptor = $convert.base64Decode(
    'CgxUYXNrU25hcHNob3QSJAoEam9icxgBIAMoCzIQLnF1ZXJhdnVlLnYxLkpvYlIEam9icxIxCg'
    'thY3RpdmVfcnVucxgCIAMoCzIQLnF1ZXJhdnVlLnYxLlJ1blIKYWN0aXZlUnVucw==');

@$core.Deprecated('Use taskEventDescriptor instead')
const TaskEvent$json = {
  '1': 'TaskEvent',
  '2': [
    {
      '1': 'job_changed',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.Job',
      '9': 0,
      '10': 'jobChanged'
    },
    {'1': 'job_removed', '3': 2, '4': 1, '5': 9, '9': 0, '10': 'jobRemoved'},
    {
      '1': 'run_changed',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.Run',
      '9': 0,
      '10': 'runChanged'
    },
  ],
  '8': [
    {'1': 'change'},
  ],
};

/// Descriptor for `TaskEvent`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List taskEventDescriptor = $convert.base64Decode(
    'CglUYXNrRXZlbnQSMwoLam9iX2NoYW5nZWQYASABKAsyEC5xdWVyYXZ1ZS52MS5Kb2JIAFIKam'
    '9iQ2hhbmdlZBIhCgtqb2JfcmVtb3ZlZBgCIAEoCUgAUgpqb2JSZW1vdmVkEjMKC3J1bl9jaGFu'
    'Z2VkGAMgASgLMhAucXVlcmF2dWUudjEuUnVuSABSCnJ1bkNoYW5nZWRCCAoGY2hhbmdl');

@$core.Deprecated('Use watchTasksResponseDescriptor instead')
const WatchTasksResponse$json = {
  '1': 'WatchTasksResponse',
  '2': [
    {
      '1': 'snapshot',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskSnapshot',
      '9': 0,
      '10': 'snapshot'
    },
    {
      '1': 'change',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskEvent',
      '9': 0,
      '10': 'change'
    },
  ],
  '8': [
    {'1': 'event'},
  ],
};

/// Descriptor for `WatchTasksResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List watchTasksResponseDescriptor = $convert.base64Decode(
    'ChJXYXRjaFRhc2tzUmVzcG9uc2USNwoIc25hcHNob3QYASABKAsyGS5xdWVyYXZ1ZS52MS5UYX'
    'NrU25hcHNob3RIAFIIc25hcHNob3QSMAoGY2hhbmdlGAIgASgLMhYucXVlcmF2dWUudjEuVGFz'
    'a0V2ZW50SABSBmNoYW5nZUIHCgVldmVudA==');

@$core.Deprecated('Use pruneRunsRequestDescriptor instead')
const PruneRunsRequest$json = {
  '1': 'PruneRunsRequest',
  '2': [
    {'1': 'job_id', '3': 1, '4': 1, '5': 9, '10': 'jobId'},
  ],
};

/// Descriptor for `PruneRunsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pruneRunsRequestDescriptor = $convert
    .base64Decode('ChBQcnVuZVJ1bnNSZXF1ZXN0EhUKBmpvYl9pZBgBIAEoCVIFam9iSWQ=');

@$core.Deprecated('Use pruneRunsResponseDescriptor instead')
const PruneRunsResponse$json = {
  '1': 'PruneRunsResponse',
  '2': [
    {'1': 'deleted', '3': 1, '4': 1, '5': 13, '10': 'deleted'},
  ],
};

/// Descriptor for `PruneRunsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pruneRunsResponseDescriptor = $convert.base64Decode(
    'ChFQcnVuZVJ1bnNSZXNwb25zZRIYCgdkZWxldGVkGAEgASgNUgdkZWxldGVk');

@$core.Deprecated('Use listChannelsRequestDescriptor instead')
const ListChannelsRequest$json = {
  '1': 'ListChannelsRequest',
};

/// Descriptor for `ListChannelsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listChannelsRequestDescriptor =
    $convert.base64Decode('ChNMaXN0Q2hhbm5lbHNSZXF1ZXN0');

@$core.Deprecated('Use listChannelsResponseDescriptor instead')
const ListChannelsResponse$json = {
  '1': 'ListChannelsResponse',
  '2': [
    {
      '1': 'channels',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Channel',
      '10': 'channels'
    },
  ],
};

/// Descriptor for `ListChannelsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listChannelsResponseDescriptor = $convert.base64Decode(
    'ChRMaXN0Q2hhbm5lbHNSZXNwb25zZRIwCghjaGFubmVscxgBIAMoCzIULnF1ZXJhdnVlLnYxLk'
    'NoYW5uZWxSCGNoYW5uZWxz');

@$core.Deprecated('Use saveChannelRequestDescriptor instead')
const SaveChannelRequest$json = {
  '1': 'SaveChannelRequest',
  '2': [
    {
      '1': 'channel',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.Channel',
      '10': 'channel'
    },
    {
      '1': 'secrets',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ChannelSecrets',
      '10': 'secrets'
    },
  ],
};

/// Descriptor for `SaveChannelRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List saveChannelRequestDescriptor = $convert.base64Decode(
    'ChJTYXZlQ2hhbm5lbFJlcXVlc3QSLgoHY2hhbm5lbBgBIAEoCzIULnF1ZXJhdnVlLnYxLkNoYW'
    '5uZWxSB2NoYW5uZWwSNQoHc2VjcmV0cxgCIAEoCzIbLnF1ZXJhdnVlLnYxLkNoYW5uZWxTZWNy'
    'ZXRzUgdzZWNyZXRz');

@$core.Deprecated('Use saveChannelResponseDescriptor instead')
const SaveChannelResponse$json = {
  '1': 'SaveChannelResponse',
  '2': [
    {
      '1': 'channel',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.Channel',
      '10': 'channel'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `SaveChannelResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List saveChannelResponseDescriptor = $convert.base64Decode(
    'ChNTYXZlQ2hhbm5lbFJlc3BvbnNlEi4KB2NoYW5uZWwYASABKAsyFC5xdWVyYXZ1ZS52MS5DaG'
    'FubmVsUgdjaGFubmVsEiwKBWVycm9yGAIgASgLMhYucXVlcmF2dWUudjEuVGFza0Vycm9yUgVl'
    'cnJvcg==');

@$core.Deprecated('Use deleteChannelRequestDescriptor instead')
const DeleteChannelRequest$json = {
  '1': 'DeleteChannelRequest',
  '2': [
    {'1': 'channel_id', '3': 1, '4': 1, '5': 9, '10': 'channelId'},
  ],
};

/// Descriptor for `DeleteChannelRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteChannelRequestDescriptor = $convert.base64Decode(
    'ChREZWxldGVDaGFubmVsUmVxdWVzdBIdCgpjaGFubmVsX2lkGAEgASgJUgljaGFubmVsSWQ=');

@$core.Deprecated('Use deleteChannelResponseDescriptor instead')
const DeleteChannelResponse$json = {
  '1': 'DeleteChannelResponse',
};

/// Descriptor for `DeleteChannelResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteChannelResponseDescriptor =
    $convert.base64Decode('ChVEZWxldGVDaGFubmVsUmVzcG9uc2U=');

@$core.Deprecated('Use testChannelRequestDescriptor instead')
const TestChannelRequest$json = {
  '1': 'TestChannelRequest',
  '2': [
    {'1': 'channel_id', '3': 1, '4': 1, '5': 9, '10': 'channelId'},
  ],
};

/// Descriptor for `TestChannelRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List testChannelRequestDescriptor =
    $convert.base64Decode(
        'ChJUZXN0Q2hhbm5lbFJlcXVlc3QSHQoKY2hhbm5lbF9pZBgBIAEoCVIJY2hhbm5lbElk');

@$core.Deprecated('Use testChannelResponseDescriptor instead')
const TestChannelResponse$json = {
  '1': 'TestChannelResponse',
  '2': [
    {'1': 'delivered', '3': 1, '4': 1, '5': 8, '10': 'delivered'},
    {'1': 'http_status', '3': 2, '4': 1, '5': 13, '10': 'httpStatus'},
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `TestChannelResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List testChannelResponseDescriptor = $convert.base64Decode(
    'ChNUZXN0Q2hhbm5lbFJlc3BvbnNlEhwKCWRlbGl2ZXJlZBgBIAEoCFIJZGVsaXZlcmVkEh8KC2'
    'h0dHBfc3RhdHVzGAIgASgNUgpodHRwU3RhdHVzEiwKBWVycm9yGAMgASgLMhYucXVlcmF2dWUu'
    'djEuVGFza0Vycm9yUgVlcnJvcg==');

@$core.Deprecated('Use getOutputRootsRequestDescriptor instead')
const GetOutputRootsRequest$json = {
  '1': 'GetOutputRootsRequest',
};

/// Descriptor for `GetOutputRootsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getOutputRootsRequestDescriptor =
    $convert.base64Decode('ChVHZXRPdXRwdXRSb290c1JlcXVlc3Q=');

@$core.Deprecated('Use getOutputRootsResponseDescriptor instead')
const GetOutputRootsResponse$json = {
  '1': 'GetOutputRootsResponse',
  '2': [
    {
      '1': 'roots',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.OutputRoot',
      '10': 'roots'
    },
  ],
};

/// Descriptor for `GetOutputRootsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getOutputRootsResponseDescriptor =
    $convert.base64Decode(
        'ChZHZXRPdXRwdXRSb290c1Jlc3BvbnNlEi0KBXJvb3RzGAEgAygLMhcucXVlcmF2dWUudjEuT3'
        'V0cHV0Um9vdFIFcm9vdHM=');

@$core.Deprecated('Use setOutputRootsRequestDescriptor instead')
const SetOutputRootsRequest$json = {
  '1': 'SetOutputRootsRequest',
  '2': [
    {
      '1': 'roots',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.OutputRoot',
      '10': 'roots'
    },
  ],
};

/// Descriptor for `SetOutputRootsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setOutputRootsRequestDescriptor = $convert.base64Decode(
    'ChVTZXRPdXRwdXRSb290c1JlcXVlc3QSLQoFcm9vdHMYASADKAsyFy5xdWVyYXZ1ZS52MS5PdX'
    'RwdXRSb290UgVyb290cw==');

@$core.Deprecated('Use setOutputRootsResponseDescriptor instead')
const SetOutputRootsResponse$json = {
  '1': 'SetOutputRootsResponse',
  '2': [
    {
      '1': 'roots',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.OutputRoot',
      '10': 'roots'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TaskError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `SetOutputRootsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setOutputRootsResponseDescriptor = $convert.base64Decode(
    'ChZTZXRPdXRwdXRSb290c1Jlc3BvbnNlEi0KBXJvb3RzGAEgAygLMhcucXVlcmF2dWUudjEuT3'
    'V0cHV0Um9vdFIFcm9vdHMSLAoFZXJyb3IYAiABKAsyFi5xdWVyYXZ1ZS52MS5UYXNrRXJyb3JS'
    'BWVycm9y');
