// This is a generated file - do not edit.
//
// Generated from queravue/v1/compare.proto.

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

@$core.Deprecated('Use compareErrorKindDescriptor instead')
const CompareErrorKind$json = {
  '1': 'CompareErrorKind',
  '2': [
    {'1': 'COMPARE_ERROR_KIND_UNSPECIFIED', '2': 0},
    {'1': 'COMPARE_ERROR_KIND_INVALID', '2': 1},
    {'1': 'COMPARE_ERROR_KIND_UNSUPPORTED', '2': 2},
    {'1': 'COMPARE_ERROR_KIND_KEY_MISSING', '2': 3},
    {'1': 'COMPARE_ERROR_KIND_TYPES_NOT_COMPARABLE', '2': 4},
    {'1': 'COMPARE_ERROR_KIND_UNMAPPED_COLUMNS', '2': 5},
    {'1': 'COMPARE_ERROR_KIND_TOO_LARGE', '2': 6},
    {'1': 'COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED', '2': 7},
    {'1': 'COMPARE_ERROR_KIND_CONFLICT', '2': 8},
    {'1': 'COMPARE_ERROR_KIND_PREFLIGHT_FAILED', '2': 9},
  ],
};

/// Descriptor for `CompareErrorKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List compareErrorKindDescriptor = $convert.base64Decode(
    'ChBDb21wYXJlRXJyb3JLaW5kEiIKHkNPTVBBUkVfRVJST1JfS0lORF9VTlNQRUNJRklFRBAAEh'
    '4KGkNPTVBBUkVfRVJST1JfS0lORF9JTlZBTElEEAESIgoeQ09NUEFSRV9FUlJPUl9LSU5EX1VO'
    'U1VQUE9SVEVEEAISIgoeQ09NUEFSRV9FUlJPUl9LSU5EX0tFWV9NSVNTSU5HEAMSKwonQ09NUE'
    'FSRV9FUlJPUl9LSU5EX1RZUEVTX05PVF9DT01QQVJBQkxFEAQSJwojQ09NUEFSRV9FUlJPUl9L'
    'SU5EX1VOTUFQUEVEX0NPTFVNTlMQBRIgChxDT01QQVJFX0VSUk9SX0tJTkRfVE9PX0xBUkdFEA'
    'YSLAooQ09NUEFSRV9FUlJPUl9LSU5EX0NPTkZJUk1BVElPTl9SRVFVSVJFRBAHEh8KG0NPTVBB'
    'UkVfRVJST1JfS0lORF9DT05GTElDVBAIEicKI0NPTVBBUkVfRVJST1JfS0lORF9QUkVGTElHSF'
    'RfRkFJTEVEEAk=');

@$core.Deprecated('Use changeRiskDescriptor instead')
const ChangeRisk$json = {
  '1': 'ChangeRisk',
  '2': [
    {'1': 'CHANGE_RISK_UNSPECIFIED', '2': 0},
    {'1': 'CHANGE_RISK_SAFE', '2': 1},
    {'1': 'CHANGE_RISK_DESTRUCTIVE', '2': 2},
    {'1': 'CHANGE_RISK_LOSSY', '2': 3},
    {'1': 'CHANGE_RISK_UNSUPPORTED', '2': 4},
  ],
};

/// Descriptor for `ChangeRisk`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List changeRiskDescriptor = $convert.base64Decode(
    'CgpDaGFuZ2VSaXNrEhsKF0NIQU5HRV9SSVNLX1VOU1BFQ0lGSUVEEAASFAoQQ0hBTkdFX1JJU0'
    'tfU0FGRRABEhsKF0NIQU5HRV9SSVNLX0RFU1RSVUNUSVZFEAISFQoRQ0hBTkdFX1JJU0tfTE9T'
    'U1kQAxIbChdDSEFOR0VfUklTS19VTlNVUFBPUlRFRBAE');

@$core.Deprecated('Use migrationDirectionDescriptor instead')
const MigrationDirection$json = {
  '1': 'MigrationDirection',
  '2': [
    {'1': 'MIGRATION_DIRECTION_UNSPECIFIED', '2': 0},
    {'1': 'MIGRATION_DIRECTION_SOURCE_TO_TARGET', '2': 1},
    {'1': 'MIGRATION_DIRECTION_TARGET_TO_SOURCE', '2': 2},
  ],
};

/// Descriptor for `MigrationDirection`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List migrationDirectionDescriptor = $convert.base64Decode(
    'ChJNaWdyYXRpb25EaXJlY3Rpb24SIwofTUlHUkFUSU9OX0RJUkVDVElPTl9VTlNQRUNJRklFRB'
    'AAEigKJE1JR1JBVElPTl9ESVJFQ1RJT05fU09VUkNFX1RPX1RBUkdFVBABEigKJE1JR1JBVElP'
    'Tl9ESVJFQ1RJT05fVEFSR0VUX1RPX1NPVVJDRRAC');

@$core.Deprecated('Use diffRowKindDescriptor instead')
const DiffRowKind$json = {
  '1': 'DiffRowKind',
  '2': [
    {'1': 'DIFF_ROW_KIND_UNSPECIFIED', '2': 0},
    {'1': 'DIFF_ROW_KIND_ONLY_SOURCE', '2': 1},
    {'1': 'DIFF_ROW_KIND_ONLY_TARGET', '2': 2},
    {'1': 'DIFF_ROW_KIND_CHANGED', '2': 3},
  ],
};

/// Descriptor for `DiffRowKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List diffRowKindDescriptor = $convert.base64Decode(
    'CgtEaWZmUm93S2luZBIdChlESUZGX1JPV19LSU5EX1VOU1BFQ0lGSUVEEAASHQoZRElGRl9ST1'
    'dfS0lORF9PTkxZX1NPVVJDRRABEh0KGURJRkZfUk9XX0tJTkRfT05MWV9UQVJHRVQQAhIZChVE'
    'SUZGX1JPV19LSU5EX0NIQU5HRUQQAw==');

@$core.Deprecated('Use syncDirectionDescriptor instead')
const SyncDirection$json = {
  '1': 'SyncDirection',
  '2': [
    {'1': 'SYNC_DIRECTION_UNSPECIFIED', '2': 0},
    {'1': 'SYNC_DIRECTION_SOURCE_TO_TARGET', '2': 1},
    {'1': 'SYNC_DIRECTION_TARGET_TO_SOURCE', '2': 2},
  ],
};

/// Descriptor for `SyncDirection`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List syncDirectionDescriptor = $convert.base64Decode(
    'Cg1TeW5jRGlyZWN0aW9uEh4KGlNZTkNfRElSRUNUSU9OX1VOU1BFQ0lGSUVEEAASIwofU1lOQ1'
    '9ESVJFQ1RJT05fU09VUkNFX1RPX1RBUkdFVBABEiMKH1NZTkNfRElSRUNUSU9OX1RBUkdFVF9U'
    'T19TT1VSQ0UQAg==');

@$core.Deprecated('Use preflightSeverityDescriptor instead')
const PreflightSeverity$json = {
  '1': 'PreflightSeverity',
  '2': [
    {'1': 'PREFLIGHT_SEVERITY_UNSPECIFIED', '2': 0},
    {'1': 'PREFLIGHT_SEVERITY_OK', '2': 1},
    {'1': 'PREFLIGHT_SEVERITY_WARNING', '2': 2},
    {'1': 'PREFLIGHT_SEVERITY_FAILED', '2': 3},
  ],
};

/// Descriptor for `PreflightSeverity`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List preflightSeverityDescriptor = $convert.base64Decode(
    'ChFQcmVmbGlnaHRTZXZlcml0eRIiCh5QUkVGTElHSFRfU0VWRVJJVFlfVU5TUEVDSUZJRUQQAB'
    'IZChVQUkVGTElHSFRfU0VWRVJJVFlfT0sQARIeChpQUkVGTElHSFRfU0VWRVJJVFlfV0FSTklO'
    'RxACEh0KGVBSRUZMSUdIVF9TRVZFUklUWV9GQUlMRUQQAw==');

@$core.Deprecated('Use syncPhaseDescriptor instead')
const SyncPhase$json = {
  '1': 'SyncPhase',
  '2': [
    {'1': 'SYNC_PHASE_UNSPECIFIED', '2': 0},
    {'1': 'SYNC_PHASE_PREFLIGHT', '2': 1},
    {'1': 'SYNC_PHASE_COPYING', '2': 2},
    {'1': 'SYNC_PHASE_STREAMING', '2': 3},
    {'1': 'SYNC_PHASE_PAUSED', '2': 4},
    {'1': 'SYNC_PHASE_NEEDS_ATTENTION', '2': 5},
  ],
};

/// Descriptor for `SyncPhase`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List syncPhaseDescriptor = $convert.base64Decode(
    'CglTeW5jUGhhc2USGgoWU1lOQ19QSEFTRV9VTlNQRUNJRklFRBAAEhgKFFNZTkNfUEhBU0VfUF'
    'JFRkxJR0hUEAESFgoSU1lOQ19QSEFTRV9DT1BZSU5HEAISGAoUU1lOQ19QSEFTRV9TVFJFQU1J'
    'TkcQAxIVChFTWU5DX1BIQVNFX1BBVVNFRBAEEh4KGlNZTkNfUEhBU0VfTkVFRFNfQVRURU5USU'
    '9OEAU=');

@$core.Deprecated('Use compareErrorDescriptor instead')
const CompareError$json = {
  '1': 'CompareError',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.CompareErrorKind',
      '10': 'kind'
    },
    {'1': 'message', '3': 2, '4': 1, '5': 9, '10': 'message'},
    {'1': 'hint', '3': 3, '4': 1, '5': 9, '10': 'hint'},
  ],
};

/// Descriptor for `CompareError`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List compareErrorDescriptor = $convert.base64Decode(
    'CgxDb21wYXJlRXJyb3ISMQoEa2luZBgBIAEoDjIdLnF1ZXJhdnVlLnYxLkNvbXBhcmVFcnJvck'
    'tpbmRSBGtpbmQSGAoHbWVzc2FnZRgCIAEoCVIHbWVzc2FnZRISCgRoaW50GAMgASgJUgRoaW50');

@$core.Deprecated('Use compareSideDescriptor instead')
const CompareSide$json = {
  '1': 'CompareSide',
  '2': [
    {'1': 'connection_id', '3': 1, '4': 1, '5': 9, '10': 'connectionId'},
    {'1': 'database', '3': 2, '4': 1, '5': 9, '10': 'database'},
    {'1': 'schema', '3': 3, '4': 1, '5': 9, '10': 'schema'},
  ],
};

/// Descriptor for `CompareSide`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List compareSideDescriptor = $convert.base64Decode(
    'CgtDb21wYXJlU2lkZRIjCg1jb25uZWN0aW9uX2lkGAEgASgJUgxjb25uZWN0aW9uSWQSGgoIZG'
    'F0YWJhc2UYAiABKAlSCGRhdGFiYXNlEhYKBnNjaGVtYRgDIAEoCVIGc2NoZW1h');

@$core.Deprecated('Use schemaDiffOptionsDescriptor instead')
const SchemaDiffOptions$json = {
  '1': 'SchemaDiffOptions',
  '2': [
    {'1': 'tables', '3': 1, '4': 3, '5': 9, '10': 'tables'},
    {'1': 'indexes', '3': 2, '4': 1, '5': 8, '10': 'indexes'},
    {'1': 'constraints', '3': 3, '4': 1, '5': 8, '10': 'constraints'},
  ],
};

/// Descriptor for `SchemaDiffOptions`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List schemaDiffOptionsDescriptor = $convert.base64Decode(
    'ChFTY2hlbWFEaWZmT3B0aW9ucxIWCgZ0YWJsZXMYASADKAlSBnRhYmxlcxIYCgdpbmRleGVzGA'
    'IgASgIUgdpbmRleGVzEiAKC2NvbnN0cmFpbnRzGAMgASgIUgtjb25zdHJhaW50cw==');

@$core.Deprecated('Use startSchemaDiffRequestDescriptor instead')
const StartSchemaDiffRequest$json = {
  '1': 'StartSchemaDiffRequest',
  '2': [
    {
      '1': 'source',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareSide',
      '10': 'source'
    },
    {
      '1': 'target',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareSide',
      '10': 'target'
    },
    {
      '1': 'options',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.SchemaDiffOptions',
      '10': 'options'
    },
  ],
};

/// Descriptor for `StartSchemaDiffRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List startSchemaDiffRequestDescriptor = $convert.base64Decode(
    'ChZTdGFydFNjaGVtYURpZmZSZXF1ZXN0EjAKBnNvdXJjZRgBIAEoCzIYLnF1ZXJhdnVlLnYxLk'
    'NvbXBhcmVTaWRlUgZzb3VyY2USMAoGdGFyZ2V0GAIgASgLMhgucXVlcmF2dWUudjEuQ29tcGFy'
    'ZVNpZGVSBnRhcmdldBI4CgdvcHRpb25zGAMgASgLMh4ucXVlcmF2dWUudjEuU2NoZW1hRGlmZk'
    '9wdGlvbnNSB29wdGlvbnM=');

@$core.Deprecated('Use startSchemaDiffResponseDescriptor instead')
const StartSchemaDiffResponse$json = {
  '1': 'StartSchemaDiffResponse',
  '2': [
    {
      '1': 'progress',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareProgress',
      '9': 0,
      '10': 'progress'
    },
    {
      '1': 'summary',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.SchemaDiffSummary',
      '9': 0,
      '10': 'summary'
    },
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '9': 0,
      '10': 'error'
    },
  ],
  '8': [
    {'1': 'event'},
  ],
};

/// Descriptor for `StartSchemaDiffResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List startSchemaDiffResponseDescriptor = $convert.base64Decode(
    'ChdTdGFydFNjaGVtYURpZmZSZXNwb25zZRI6Cghwcm9ncmVzcxgBIAEoCzIcLnF1ZXJhdnVlLn'
    'YxLkNvbXBhcmVQcm9ncmVzc0gAUghwcm9ncmVzcxI6CgdzdW1tYXJ5GAIgASgLMh4ucXVlcmF2'
    'dWUudjEuU2NoZW1hRGlmZlN1bW1hcnlIAFIHc3VtbWFyeRIxCgVlcnJvchgDIAEoCzIZLnF1ZX'
    'JhdnVlLnYxLkNvbXBhcmVFcnJvckgAUgVlcnJvckIHCgVldmVudA==');

@$core.Deprecated('Use compareProgressDescriptor instead')
const CompareProgress$json = {
  '1': 'CompareProgress',
  '2': [
    {'1': 'step', '3': 1, '4': 1, '5': 9, '10': 'step'},
    {'1': 'done', '3': 2, '4': 1, '5': 4, '10': 'done'},
    {'1': 'total', '3': 3, '4': 1, '5': 4, '10': 'total'},
  ],
};

/// Descriptor for `CompareProgress`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List compareProgressDescriptor = $convert.base64Decode(
    'Cg9Db21wYXJlUHJvZ3Jlc3MSEgoEc3RlcBgBIAEoCVIEc3RlcBISCgRkb25lGAIgASgEUgRkb2'
    '5lEhQKBXRvdGFsGAMgASgEUgV0b3RhbA==');

@$core.Deprecated('Use schemaDiffSummaryDescriptor instead')
const SchemaDiffSummary$json = {
  '1': 'SchemaDiffSummary',
  '2': [
    {'1': 'diff_id', '3': 1, '4': 1, '5': 9, '10': 'diffId'},
    {'1': 'change_count', '3': 2, '4': 1, '5': 4, '10': 'changeCount'},
    {
      '1': 'by_risk',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.SchemaDiffSummary.ByRiskEntry',
      '10': 'byRisk'
    },
    {'1': 'not_migrated', '3': 4, '4': 3, '5': 9, '10': 'notMigrated'},
    {
      '1': 'unsupported_objects',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.SchemaDiffSummary.UnsupportedObjectsEntry',
      '10': 'unsupportedObjects'
    },
  ],
  '3': [
    SchemaDiffSummary_ByRiskEntry$json,
    SchemaDiffSummary_UnsupportedObjectsEntry$json
  ],
};

@$core.Deprecated('Use schemaDiffSummaryDescriptor instead')
const SchemaDiffSummary_ByRiskEntry$json = {
  '1': 'ByRiskEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 4, '10': 'value'},
  ],
  '7': {'7': true},
};

@$core.Deprecated('Use schemaDiffSummaryDescriptor instead')
const SchemaDiffSummary_UnsupportedObjectsEntry$json = {
  '1': 'UnsupportedObjectsEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 4, '10': 'value'},
  ],
  '7': {'7': true},
};

/// Descriptor for `SchemaDiffSummary`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List schemaDiffSummaryDescriptor = $convert.base64Decode(
    'ChFTY2hlbWFEaWZmU3VtbWFyeRIXCgdkaWZmX2lkGAEgASgJUgZkaWZmSWQSIQoMY2hhbmdlX2'
    'NvdW50GAIgASgEUgtjaGFuZ2VDb3VudBJDCgdieV9yaXNrGAMgAygLMioucXVlcmF2dWUudjEu'
    'U2NoZW1hRGlmZlN1bW1hcnkuQnlSaXNrRW50cnlSBmJ5UmlzaxIhCgxub3RfbWlncmF0ZWQYBC'
    'ADKAlSC25vdE1pZ3JhdGVkEmcKE3Vuc3VwcG9ydGVkX29iamVjdHMYBSADKAsyNi5xdWVyYXZ1'
    'ZS52MS5TY2hlbWFEaWZmU3VtbWFyeS5VbnN1cHBvcnRlZE9iamVjdHNFbnRyeVISdW5zdXBwb3'
    'J0ZWRPYmplY3RzGjkKC0J5Umlza0VudHJ5EhAKA2tleRgBIAEoCVIDa2V5EhQKBXZhbHVlGAIg'
    'ASgEUgV2YWx1ZToCOAEaRQoXVW5zdXBwb3J0ZWRPYmplY3RzRW50cnkSEAoDa2V5GAEgASgJUg'
    'NrZXkSFAoFdmFsdWUYAiABKARSBXZhbHVlOgI4AQ==');

@$core.Deprecated('Use schemaChangeItemDescriptor instead')
const SchemaChangeItem$json = {
  '1': 'SchemaChangeItem',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {
      '1': 'change',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.SchemaChange',
      '10': 'change'
    },
    {
      '1': 'risk',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.ChangeRisk',
      '10': 'risk'
    },
    {'1': 'reason', '3': 4, '4': 1, '5': 9, '10': 'reason'},
    {
      '1': 'table',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TableRef',
      '10': 'table'
    },
    {'1': 'breaks_views', '3': 6, '4': 3, '5': 9, '10': 'breaksViews'},
    {'1': 'depends_on', '3': 7, '4': 3, '5': 9, '10': 'dependsOn'},
    {
      '1': 'possible_rename_with',
      '3': 8,
      '4': 1,
      '5': 9,
      '10': 'possibleRenameWith'
    },
  ],
};

/// Descriptor for `SchemaChangeItem`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List schemaChangeItemDescriptor = $convert.base64Decode(
    'ChBTY2hlbWFDaGFuZ2VJdGVtEg4KAmlkGAEgASgJUgJpZBIxCgZjaGFuZ2UYAiABKAsyGS5xdW'
    'VyYXZ1ZS52MS5TY2hlbWFDaGFuZ2VSBmNoYW5nZRIrCgRyaXNrGAMgASgOMhcucXVlcmF2dWUu'
    'djEuQ2hhbmdlUmlza1IEcmlzaxIWCgZyZWFzb24YBCABKAlSBnJlYXNvbhIrCgV0YWJsZRgFIA'
    'EoCzIVLnF1ZXJhdnVlLnYxLlRhYmxlUmVmUgV0YWJsZRIhCgxicmVha3Nfdmlld3MYBiADKAlS'
    'C2JyZWFrc1ZpZXdzEh0KCmRlcGVuZHNfb24YByADKAlSCWRlcGVuZHNPbhIwChRwb3NzaWJsZV'
    '9yZW5hbWVfd2l0aBgIIAEoCVIScG9zc2libGVSZW5hbWVXaXRo');

@$core.Deprecated('Use getSchemaDiffRequestDescriptor instead')
const GetSchemaDiffRequest$json = {
  '1': 'GetSchemaDiffRequest',
  '2': [
    {'1': 'diff_id', '3': 1, '4': 1, '5': 9, '10': 'diffId'},
    {'1': 'page_token', '3': 2, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `GetSchemaDiffRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getSchemaDiffRequestDescriptor = $convert.base64Decode(
    'ChRHZXRTY2hlbWFEaWZmUmVxdWVzdBIXCgdkaWZmX2lkGAEgASgJUgZkaWZmSWQSHQoKcGFnZV'
    '90b2tlbhgCIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use getSchemaDiffResponseDescriptor instead')
const GetSchemaDiffResponse$json = {
  '1': 'GetSchemaDiffResponse',
  '2': [
    {
      '1': 'changes',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.SchemaChangeItem',
      '10': 'changes'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `GetSchemaDiffResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getSchemaDiffResponseDescriptor = $convert.base64Decode(
    'ChVHZXRTY2hlbWFEaWZmUmVzcG9uc2USNwoHY2hhbmdlcxgBIAMoCzIdLnF1ZXJhdnVlLnYxLl'
    'NjaGVtYUNoYW5nZUl0ZW1SB2NoYW5nZXMSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJUg1uZXh0'
    'UGFnZVRva2VuEi8KBWVycm9yGAMgASgLMhkucXVlcmF2dWUudjEuQ29tcGFyZUVycm9yUgVlcn'
    'Jvcg==');

@$core.Deprecated('Use buildMigrationRequestDescriptor instead')
const BuildMigrationRequest$json = {
  '1': 'BuildMigrationRequest',
  '2': [
    {'1': 'diff_id', '3': 1, '4': 1, '5': 9, '10': 'diffId'},
    {
      '1': 'selected_change_ids',
      '3': 2,
      '4': 3,
      '5': 9,
      '10': 'selectedChangeIds'
    },
    {
      '1': 'direction',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.MigrationDirection',
      '10': 'direction'
    },
  ],
};

/// Descriptor for `BuildMigrationRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List buildMigrationRequestDescriptor = $convert.base64Decode(
    'ChVCdWlsZE1pZ3JhdGlvblJlcXVlc3QSFwoHZGlmZl9pZBgBIAEoCVIGZGlmZklkEi4KE3NlbG'
    'VjdGVkX2NoYW5nZV9pZHMYAiADKAlSEXNlbGVjdGVkQ2hhbmdlSWRzEj0KCWRpcmVjdGlvbhgD'
    'IAEoDjIfLnF1ZXJhdnVlLnYxLk1pZ3JhdGlvbkRpcmVjdGlvblIJZGlyZWN0aW9u');

@$core.Deprecated('Use buildMigrationResponseDescriptor instead')
const BuildMigrationResponse$json = {
  '1': 'BuildMigrationResponse',
  '2': [
    {
      '1': 'statements',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.DdlStatement',
      '10': 'statements'
    },
    {'1': 'warnings', '3': 2, '4': 3, '5': 9, '10': 'warnings'},
    {'1': 'added_change_ids', '3': 3, '4': 3, '5': 9, '10': 'addedChangeIds'},
    {'1': 'transactional', '3': 4, '4': 1, '5': 8, '10': 'transactional'},
    {
      '1': 'error',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `BuildMigrationResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List buildMigrationResponseDescriptor = $convert.base64Decode(
    'ChZCdWlsZE1pZ3JhdGlvblJlc3BvbnNlEjkKCnN0YXRlbWVudHMYASADKAsyGS5xdWVyYXZ1ZS'
    '52MS5EZGxTdGF0ZW1lbnRSCnN0YXRlbWVudHMSGgoId2FybmluZ3MYAiADKAlSCHdhcm5pbmdz'
    'EigKEGFkZGVkX2NoYW5nZV9pZHMYAyADKAlSDmFkZGVkQ2hhbmdlSWRzEiQKDXRyYW5zYWN0aW'
    '9uYWwYBCABKAhSDXRyYW5zYWN0aW9uYWwSLwoFZXJyb3IYBSABKAsyGS5xdWVyYXZ1ZS52MS5D'
    'b21wYXJlRXJyb3JSBWVycm9y');

@$core.Deprecated('Use applyMigrationRequestDescriptor instead')
const ApplyMigrationRequest$json = {
  '1': 'ApplyMigrationRequest',
  '2': [
    {'1': 'diff_id', '3': 1, '4': 1, '5': 9, '10': 'diffId'},
    {
      '1': 'selected_change_ids',
      '3': 2,
      '4': 3,
      '5': 9,
      '10': 'selectedChangeIds'
    },
    {
      '1': 'direction',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.MigrationDirection',
      '10': 'direction'
    },
    {'1': 'confirmed', '3': 4, '4': 1, '5': 8, '10': 'confirmed'},
    {
      '1': 'acknowledged_change_ids',
      '3': 5,
      '4': 3,
      '5': 9,
      '10': 'acknowledgedChangeIds'
    },
  ],
};

/// Descriptor for `ApplyMigrationRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List applyMigrationRequestDescriptor = $convert.base64Decode(
    'ChVBcHBseU1pZ3JhdGlvblJlcXVlc3QSFwoHZGlmZl9pZBgBIAEoCVIGZGlmZklkEi4KE3NlbG'
    'VjdGVkX2NoYW5nZV9pZHMYAiADKAlSEXNlbGVjdGVkQ2hhbmdlSWRzEj0KCWRpcmVjdGlvbhgD'
    'IAEoDjIfLnF1ZXJhdnVlLnYxLk1pZ3JhdGlvbkRpcmVjdGlvblIJZGlyZWN0aW9uEhwKCWNvbm'
    'Zpcm1lZBgEIAEoCFIJY29uZmlybWVkEjYKF2Fja25vd2xlZGdlZF9jaGFuZ2VfaWRzGAUgAygJ'
    'UhVhY2tub3dsZWRnZWRDaGFuZ2VJZHM=');

@$core.Deprecated('Use applyMigrationResponseDescriptor instead')
const ApplyMigrationResponse$json = {
  '1': 'ApplyMigrationResponse',
  '2': [
    {'1': 'executed', '3': 1, '4': 1, '5': 4, '10': 'executed'},
    {'1': 'total', '3': 2, '4': 1, '5': 4, '10': 'total'},
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `ApplyMigrationResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List applyMigrationResponseDescriptor = $convert.base64Decode(
    'ChZBcHBseU1pZ3JhdGlvblJlc3BvbnNlEhoKCGV4ZWN1dGVkGAEgASgEUghleGVjdXRlZBIUCg'
    'V0b3RhbBgCIAEoBFIFdG90YWwSLwoFZXJyb3IYAyABKAsyGS5xdWVyYXZ1ZS52MS5Db21wYXJl'
    'RXJyb3JSBWVycm9y');

@$core.Deprecated('Use tablePairDescriptor instead')
const TablePair$json = {
  '1': 'TablePair',
  '2': [
    {
      '1': 'source',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TableRef',
      '10': 'source'
    },
    {
      '1': 'target',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.TableRef',
      '10': 'target'
    },
    {'1': 'key_columns', '3': 3, '4': 3, '5': 9, '10': 'keyColumns'},
    {
      '1': 'column_map',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.TablePair.ColumnMapEntry',
      '10': 'columnMap'
    },
    {'1': 'ignored_columns', '3': 5, '4': 3, '5': 9, '10': 'ignoredColumns'},
    {
      '1': 'tolerances',
      '3': 6,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.TablePair.TolerancesEntry',
      '10': 'tolerances'
    },
    {
      '1': 'ignored_target_columns',
      '3': 7,
      '4': 3,
      '5': 9,
      '10': 'ignoredTargetColumns'
    },
  ],
  '3': [TablePair_ColumnMapEntry$json, TablePair_TolerancesEntry$json],
};

@$core.Deprecated('Use tablePairDescriptor instead')
const TablePair_ColumnMapEntry$json = {
  '1': 'ColumnMapEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 9, '10': 'value'},
  ],
  '7': {'7': true},
};

@$core.Deprecated('Use tablePairDescriptor instead')
const TablePair_TolerancesEntry$json = {
  '1': 'TolerancesEntry',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 1, '10': 'value'},
  ],
  '7': {'7': true},
};

/// Descriptor for `TablePair`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List tablePairDescriptor = $convert.base64Decode(
    'CglUYWJsZVBhaXISLQoGc291cmNlGAEgASgLMhUucXVlcmF2dWUudjEuVGFibGVSZWZSBnNvdX'
    'JjZRItCgZ0YXJnZXQYAiABKAsyFS5xdWVyYXZ1ZS52MS5UYWJsZVJlZlIGdGFyZ2V0Eh8KC2tl'
    'eV9jb2x1bW5zGAMgAygJUgprZXlDb2x1bW5zEkQKCmNvbHVtbl9tYXAYBCADKAsyJS5xdWVyYX'
    'Z1ZS52MS5UYWJsZVBhaXIuQ29sdW1uTWFwRW50cnlSCWNvbHVtbk1hcBInCg9pZ25vcmVkX2Nv'
    'bHVtbnMYBSADKAlSDmlnbm9yZWRDb2x1bW5zEkYKCnRvbGVyYW5jZXMYBiADKAsyJi5xdWVyYX'
    'Z1ZS52MS5UYWJsZVBhaXIuVG9sZXJhbmNlc0VudHJ5Ugp0b2xlcmFuY2VzEjQKFmlnbm9yZWRf'
    'dGFyZ2V0X2NvbHVtbnMYByADKAlSFGlnbm9yZWRUYXJnZXRDb2x1bW5zGjwKDkNvbHVtbk1hcE'
    'VudHJ5EhAKA2tleRgBIAEoCVIDa2V5EhQKBXZhbHVlGAIgASgJUgV2YWx1ZToCOAEaPQoPVG9s'
    'ZXJhbmNlc0VudHJ5EhAKA2tleRgBIAEoCVIDa2V5EhQKBXZhbHVlGAIgASgBUgV2YWx1ZToCOA'
    'E=');

@$core.Deprecated('Use proposeTablePairsRequestDescriptor instead')
const ProposeTablePairsRequest$json = {
  '1': 'ProposeTablePairsRequest',
  '2': [
    {
      '1': 'source',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareSide',
      '10': 'source'
    },
    {
      '1': 'target',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareSide',
      '10': 'target'
    },
  ],
};

/// Descriptor for `ProposeTablePairsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List proposeTablePairsRequestDescriptor = $convert.base64Decode(
    'ChhQcm9wb3NlVGFibGVQYWlyc1JlcXVlc3QSMAoGc291cmNlGAEgASgLMhgucXVlcmF2dWUudj'
    'EuQ29tcGFyZVNpZGVSBnNvdXJjZRIwCgZ0YXJnZXQYAiABKAsyGC5xdWVyYXZ1ZS52MS5Db21w'
    'YXJlU2lkZVIGdGFyZ2V0');

@$core.Deprecated('Use proposeTablePairsResponseDescriptor instead')
const ProposeTablePairsResponse$json = {
  '1': 'ProposeTablePairsResponse',
  '2': [
    {
      '1': 'pairs',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.TablePair',
      '10': 'pairs'
    },
    {
      '1': 'refused',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '10': 'refused'
    },
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `ProposeTablePairsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List proposeTablePairsResponseDescriptor = $convert.base64Decode(
    'ChlQcm9wb3NlVGFibGVQYWlyc1Jlc3BvbnNlEiwKBXBhaXJzGAEgAygLMhYucXVlcmF2dWUudj'
    'EuVGFibGVQYWlyUgVwYWlycxIzCgdyZWZ1c2VkGAIgAygLMhkucXVlcmF2dWUudjEuQ29tcGFy'
    'ZUVycm9yUgdyZWZ1c2VkEi8KBWVycm9yGAMgASgLMhkucXVlcmF2dWUudjEuQ29tcGFyZUVycm'
    '9yUgVlcnJvcg==');

@$core.Deprecated('Use dataDiffOptionsDescriptor instead')
const DataDiffOptions$json = {
  '1': 'DataDiffOptions',
  '2': [
    {'1': 'disk_cap_bytes', '3': 1, '4': 1, '5': 4, '10': 'diskCapBytes'},
    {
      '1': 'throttle_rows_per_second',
      '3': 2,
      '4': 1,
      '5': 13,
      '10': 'throttleRowsPerSecond'
    },
  ],
};

/// Descriptor for `DataDiffOptions`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List dataDiffOptionsDescriptor = $convert.base64Decode(
    'Cg9EYXRhRGlmZk9wdGlvbnMSJAoOZGlza19jYXBfYnl0ZXMYASABKARSDGRpc2tDYXBCeXRlcx'
    'I3Chh0aHJvdHRsZV9yb3dzX3Blcl9zZWNvbmQYAiABKA1SFXRocm90dGxlUm93c1BlclNlY29u'
    'ZA==');

@$core.Deprecated('Use startDataDiffRequestDescriptor instead')
const StartDataDiffRequest$json = {
  '1': 'StartDataDiffRequest',
  '2': [
    {
      '1': 'source',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareSide',
      '10': 'source'
    },
    {
      '1': 'target',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareSide',
      '10': 'target'
    },
    {
      '1': 'pairs',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.TablePair',
      '10': 'pairs'
    },
    {
      '1': 'options',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.DataDiffOptions',
      '10': 'options'
    },
  ],
};

/// Descriptor for `StartDataDiffRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List startDataDiffRequestDescriptor = $convert.base64Decode(
    'ChRTdGFydERhdGFEaWZmUmVxdWVzdBIwCgZzb3VyY2UYASABKAsyGC5xdWVyYXZ1ZS52MS5Db2'
    '1wYXJlU2lkZVIGc291cmNlEjAKBnRhcmdldBgCIAEoCzIYLnF1ZXJhdnVlLnYxLkNvbXBhcmVT'
    'aWRlUgZ0YXJnZXQSLAoFcGFpcnMYAyADKAsyFi5xdWVyYXZ1ZS52MS5UYWJsZVBhaXJSBXBhaX'
    'JzEjYKB29wdGlvbnMYBCABKAsyHC5xdWVyYXZ1ZS52MS5EYXRhRGlmZk9wdGlvbnNSB29wdGlv'
    'bnM=');

@$core.Deprecated('Use pairCountsDescriptor instead')
const PairCounts$json = {
  '1': 'PairCounts',
  '2': [
    {'1': 'pair', '3': 1, '4': 1, '5': 13, '10': 'pair'},
    {'1': 'only_source', '3': 2, '4': 1, '5': 4, '10': 'onlySource'},
    {'1': 'only_target', '3': 3, '4': 1, '5': 4, '10': 'onlyTarget'},
    {'1': 'changed', '3': 4, '4': 1, '5': 4, '10': 'changed'},
    {'1': 'same', '3': 5, '4': 1, '5': 4, '10': 'same'},
    {'1': 'columns_compared', '3': 6, '4': 1, '5': 13, '10': 'columnsCompared'},
    {'1': 'columns_total', '3': 7, '4': 1, '5': 13, '10': 'columnsTotal'},
    {'1': 'warnings', '3': 8, '4': 3, '5': 9, '10': 'warnings'},
  ],
};

/// Descriptor for `PairCounts`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List pairCountsDescriptor = $convert.base64Decode(
    'CgpQYWlyQ291bnRzEhIKBHBhaXIYASABKA1SBHBhaXISHwoLb25seV9zb3VyY2UYAiABKARSCm'
    '9ubHlTb3VyY2USHwoLb25seV90YXJnZXQYAyABKARSCm9ubHlUYXJnZXQSGAoHY2hhbmdlZBgE'
    'IAEoBFIHY2hhbmdlZBISCgRzYW1lGAUgASgEUgRzYW1lEikKEGNvbHVtbnNfY29tcGFyZWQYBi'
    'ABKA1SD2NvbHVtbnNDb21wYXJlZBIjCg1jb2x1bW5zX3RvdGFsGAcgASgNUgxjb2x1bW5zVG90'
    'YWwSGgoId2FybmluZ3MYCCADKAlSCHdhcm5pbmdz');

@$core.Deprecated('Use startDataDiffResponseDescriptor instead')
const StartDataDiffResponse$json = {
  '1': 'StartDataDiffResponse',
  '2': [
    {
      '1': 'progress',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.DataDiffProgress',
      '9': 0,
      '10': 'progress'
    },
    {
      '1': 'pair_done',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PairCounts',
      '9': 0,
      '10': 'pairDone'
    },
    {
      '1': 'done',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.DataDiffDone',
      '9': 0,
      '10': 'done'
    },
    {
      '1': 'error',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '9': 0,
      '10': 'error'
    },
  ],
  '8': [
    {'1': 'event'},
  ],
};

/// Descriptor for `StartDataDiffResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List startDataDiffResponseDescriptor = $convert.base64Decode(
    'ChVTdGFydERhdGFEaWZmUmVzcG9uc2USOwoIcHJvZ3Jlc3MYASABKAsyHS5xdWVyYXZ1ZS52MS'
    '5EYXRhRGlmZlByb2dyZXNzSABSCHByb2dyZXNzEjYKCXBhaXJfZG9uZRgCIAEoCzIXLnF1ZXJh'
    'dnVlLnYxLlBhaXJDb3VudHNIAFIIcGFpckRvbmUSLwoEZG9uZRgDIAEoCzIZLnF1ZXJhdnVlLn'
    'YxLkRhdGFEaWZmRG9uZUgAUgRkb25lEjEKBWVycm9yGAQgASgLMhkucXVlcmF2dWUudjEuQ29t'
    'cGFyZUVycm9ySABSBWVycm9yQgcKBWV2ZW50');

@$core.Deprecated('Use dataDiffProgressDescriptor instead')
const DataDiffProgress$json = {
  '1': 'DataDiffProgress',
  '2': [
    {'1': 'pair', '3': 1, '4': 1, '5': 13, '10': 'pair'},
    {'1': 'source_rows', '3': 2, '4': 1, '5': 4, '10': 'sourceRows'},
    {'1': 'target_rows', '3': 3, '4': 1, '5': 4, '10': 'targetRows'},
  ],
};

/// Descriptor for `DataDiffProgress`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List dataDiffProgressDescriptor = $convert.base64Decode(
    'ChBEYXRhRGlmZlByb2dyZXNzEhIKBHBhaXIYASABKA1SBHBhaXISHwoLc291cmNlX3Jvd3MYAi'
    'ABKARSCnNvdXJjZVJvd3MSHwoLdGFyZ2V0X3Jvd3MYAyABKARSCnRhcmdldFJvd3M=');

@$core.Deprecated('Use dataDiffDoneDescriptor instead')
const DataDiffDone$json = {
  '1': 'DataDiffDone',
  '2': [
    {'1': 'diff_id', '3': 1, '4': 1, '5': 9, '10': 'diffId'},
    {
      '1': 'read_at',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'readAt'
    },
  ],
};

/// Descriptor for `DataDiffDone`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List dataDiffDoneDescriptor = $convert.base64Decode(
    'CgxEYXRhRGlmZkRvbmUSFwoHZGlmZl9pZBgBIAEoCVIGZGlmZklkEjMKB3JlYWRfYXQYAiABKA'
    'syGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgZyZWFkQXQ=');

@$core.Deprecated('Use keyValuesDescriptor instead')
const KeyValues$json = {
  '1': 'KeyValues',
  '2': [
    {'1': 'values', '3': 1, '4': 3, '5': 9, '10': 'values'},
  ],
};

/// Descriptor for `KeyValues`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List keyValuesDescriptor =
    $convert.base64Decode('CglLZXlWYWx1ZXMSFgoGdmFsdWVzGAEgAygJUgZ2YWx1ZXM=');

@$core.Deprecated('Use listDiffRowsRequestDescriptor instead')
const ListDiffRowsRequest$json = {
  '1': 'ListDiffRowsRequest',
  '2': [
    {'1': 'diff_id', '3': 1, '4': 1, '5': 9, '10': 'diffId'},
    {'1': 'pair', '3': 2, '4': 1, '5': 13, '10': 'pair'},
    {
      '1': 'kind',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.DiffRowKind',
      '10': 'kind'
    },
    {
      '1': 'key_filter',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.KeyValues',
      '10': 'keyFilter'
    },
    {'1': 'page_token', '3': 5, '4': 1, '5': 9, '10': 'pageToken'},
    {'1': 'page_size', '3': 6, '4': 1, '5': 13, '10': 'pageSize'},
  ],
};

/// Descriptor for `ListDiffRowsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listDiffRowsRequestDescriptor = $convert.base64Decode(
    'ChNMaXN0RGlmZlJvd3NSZXF1ZXN0EhcKB2RpZmZfaWQYASABKAlSBmRpZmZJZBISCgRwYWlyGA'
    'IgASgNUgRwYWlyEiwKBGtpbmQYAyABKA4yGC5xdWVyYXZ1ZS52MS5EaWZmUm93S2luZFIEa2lu'
    'ZBI1CgprZXlfZmlsdGVyGAQgASgLMhYucXVlcmF2dWUudjEuS2V5VmFsdWVzUglrZXlGaWx0ZX'
    'ISHQoKcGFnZV90b2tlbhgFIAEoCVIJcGFnZVRva2VuEhsKCXBhZ2Vfc2l6ZRgGIAEoDVIIcGFn'
    'ZVNpemU=');

@$core.Deprecated('Use diffRowRefDescriptor instead')
const DiffRowRef$json = {
  '1': 'DiffRowRef',
  '2': [
    {
      '1': 'key',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.KeyValues',
      '10': 'key'
    },
    {
      '1': 'kind',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.DiffRowKind',
      '10': 'kind'
    },
  ],
};

/// Descriptor for `DiffRowRef`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List diffRowRefDescriptor = $convert.base64Decode(
    'CgpEaWZmUm93UmVmEigKA2tleRgBIAEoCzIWLnF1ZXJhdnVlLnYxLktleVZhbHVlc1IDa2V5Ei'
    'wKBGtpbmQYAiABKA4yGC5xdWVyYXZ1ZS52MS5EaWZmUm93S2luZFIEa2luZA==');

@$core.Deprecated('Use listDiffRowsResponseDescriptor instead')
const ListDiffRowsResponse$json = {
  '1': 'ListDiffRowsResponse',
  '2': [
    {
      '1': 'rows',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.DiffRowRef',
      '10': 'rows'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `ListDiffRowsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listDiffRowsResponseDescriptor = $convert.base64Decode(
    'ChRMaXN0RGlmZlJvd3NSZXNwb25zZRIrCgRyb3dzGAEgAygLMhcucXVlcmF2dWUudjEuRGlmZl'
    'Jvd1JlZlIEcm93cxImCg9uZXh0X3BhZ2VfdG9rZW4YAiABKAlSDW5leHRQYWdlVG9rZW4SLwoF'
    'ZXJyb3IYAyABKAsyGS5xdWVyYXZ1ZS52MS5Db21wYXJlRXJyb3JSBWVycm9y');

@$core.Deprecated('Use getRowPairsRequestDescriptor instead')
const GetRowPairsRequest$json = {
  '1': 'GetRowPairsRequest',
  '2': [
    {'1': 'diff_id', '3': 1, '4': 1, '5': 9, '10': 'diffId'},
    {'1': 'pair', '3': 2, '4': 1, '5': 13, '10': 'pair'},
    {
      '1': 'keys',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.KeyValues',
      '10': 'keys'
    },
  ],
};

/// Descriptor for `GetRowPairsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getRowPairsRequestDescriptor = $convert.base64Decode(
    'ChJHZXRSb3dQYWlyc1JlcXVlc3QSFwoHZGlmZl9pZBgBIAEoCVIGZGlmZklkEhIKBHBhaXIYAi'
    'ABKA1SBHBhaXISKgoEa2V5cxgDIAMoCzIWLnF1ZXJhdnVlLnYxLktleVZhbHVlc1IEa2V5cw==');

@$core.Deprecated('Use rowSideDescriptor instead')
const RowSide$json = {
  '1': 'RowSide',
  '2': [
    {'1': 'present', '3': 1, '4': 1, '5': 8, '10': 'present'},
    {'1': 'columns', '3': 2, '4': 3, '5': 9, '10': 'columns'},
    {'1': 'values', '3': 3, '4': 3, '5': 9, '10': 'values'},
    {
      '1': 'differing_columns',
      '3': 4,
      '4': 3,
      '5': 9,
      '10': 'differingColumns'
    },
  ],
};

/// Descriptor for `RowSide`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rowSideDescriptor = $convert.base64Decode(
    'CgdSb3dTaWRlEhgKB3ByZXNlbnQYASABKAhSB3ByZXNlbnQSGAoHY29sdW1ucxgCIAMoCVIHY2'
    '9sdW1ucxIWCgZ2YWx1ZXMYAyADKAlSBnZhbHVlcxIrChFkaWZmZXJpbmdfY29sdW1ucxgEIAMo'
    'CVIQZGlmZmVyaW5nQ29sdW1ucw==');

@$core.Deprecated('Use rowPairDescriptor instead')
const RowPair$json = {
  '1': 'RowPair',
  '2': [
    {
      '1': 'key',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.KeyValues',
      '10': 'key'
    },
    {
      '1': 'source',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RowSide',
      '10': 'source'
    },
    {
      '1': 'target',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RowSide',
      '10': 'target'
    },
  ],
};

/// Descriptor for `RowPair`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rowPairDescriptor = $convert.base64Decode(
    'CgdSb3dQYWlyEigKA2tleRgBIAEoCzIWLnF1ZXJhdnVlLnYxLktleVZhbHVlc1IDa2V5EiwKBn'
    'NvdXJjZRgCIAEoCzIULnF1ZXJhdnVlLnYxLlJvd1NpZGVSBnNvdXJjZRIsCgZ0YXJnZXQYAyAB'
    'KAsyFC5xdWVyYXZ1ZS52MS5Sb3dTaWRlUgZ0YXJnZXQ=');

@$core.Deprecated('Use getRowPairsResponseDescriptor instead')
const GetRowPairsResponse$json = {
  '1': 'GetRowPairsResponse',
  '2': [
    {
      '1': 'pairs',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.RowPair',
      '10': 'pairs'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `GetRowPairsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getRowPairsResponseDescriptor = $convert.base64Decode(
    'ChNHZXRSb3dQYWlyc1Jlc3BvbnNlEioKBXBhaXJzGAEgAygLMhQucXVlcmF2dWUudjEuUm93UG'
    'FpclIFcGFpcnMSLwoFZXJyb3IYAiABKAsyGS5xdWVyYXZ1ZS52MS5Db21wYXJlRXJyb3JSBWVy'
    'cm9y');

@$core.Deprecated('Use syncSelectionDescriptor instead')
const SyncSelection$json = {
  '1': 'SyncSelection',
  '2': [
    {'1': 'pair', '3': 1, '4': 1, '5': 13, '10': 'pair'},
    {
      '1': 'kinds',
      '3': 2,
      '4': 3,
      '5': 14,
      '6': '.queravue.v1.DiffRowKind',
      '10': 'kinds'
    },
    {
      '1': 'keys',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.KeyValues',
      '10': 'keys'
    },
  ],
};

/// Descriptor for `SyncSelection`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List syncSelectionDescriptor = $convert.base64Decode(
    'Cg1TeW5jU2VsZWN0aW9uEhIKBHBhaXIYASABKA1SBHBhaXISLgoFa2luZHMYAiADKA4yGC5xdW'
    'VyYXZ1ZS52MS5EaWZmUm93S2luZFIFa2luZHMSKgoEa2V5cxgDIAMoCzIWLnF1ZXJhdnVlLnYx'
    'LktleVZhbHVlc1IEa2V5cw==');

@$core.Deprecated('Use buildSyncScriptRequestDescriptor instead')
const BuildSyncScriptRequest$json = {
  '1': 'BuildSyncScriptRequest',
  '2': [
    {'1': 'diff_id', '3': 1, '4': 1, '5': 9, '10': 'diffId'},
    {
      '1': 'selections',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.SyncSelection',
      '10': 'selections'
    },
    {
      '1': 'direction',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.SyncDirection',
      '10': 'direction'
    },
    {'1': 'include_deletes', '3': 4, '4': 1, '5': 8, '10': 'includeDeletes'},
  ],
};

/// Descriptor for `BuildSyncScriptRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List buildSyncScriptRequestDescriptor = $convert.base64Decode(
    'ChZCdWlsZFN5bmNTY3JpcHRSZXF1ZXN0EhcKB2RpZmZfaWQYASABKAlSBmRpZmZJZBI6CgpzZW'
    'xlY3Rpb25zGAIgAygLMhoucXVlcmF2dWUudjEuU3luY1NlbGVjdGlvblIKc2VsZWN0aW9ucxI4'
    'CglkaXJlY3Rpb24YAyABKA4yGi5xdWVyYXZ1ZS52MS5TeW5jRGlyZWN0aW9uUglkaXJlY3Rpb2'
    '4SJwoPaW5jbHVkZV9kZWxldGVzGAQgASgIUg5pbmNsdWRlRGVsZXRlcw==');

@$core.Deprecated('Use buildSyncScriptResponseDescriptor instead')
const BuildSyncScriptResponse$json = {
  '1': 'BuildSyncScriptResponse',
  '2': [
    {'1': 'script', '3': 1, '4': 1, '5': 9, '10': 'script'},
    {
      '1': 'read_at',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'readAt'
    },
    {
      '1': 'counts',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PairCounts',
      '10': 'counts'
    },
    {
      '1': 'error',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `BuildSyncScriptResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List buildSyncScriptResponseDescriptor = $convert.base64Decode(
    'ChdCdWlsZFN5bmNTY3JpcHRSZXNwb25zZRIWCgZzY3JpcHQYASABKAlSBnNjcmlwdBIzCgdyZW'
    'FkX2F0GAIgASgLMhouZ29vZ2xlLnByb3RvYnVmLlRpbWVzdGFtcFIGcmVhZEF0Ei8KBmNvdW50'
    'cxgDIAEoCzIXLnF1ZXJhdnVlLnYxLlBhaXJDb3VudHNSBmNvdW50cxIvCgVlcnJvchgEIAEoCz'
    'IZLnF1ZXJhdnVlLnYxLkNvbXBhcmVFcnJvclIFZXJyb3I=');

@$core.Deprecated('Use applySyncRequestDescriptor instead')
const ApplySyncRequest$json = {
  '1': 'ApplySyncRequest',
  '2': [
    {'1': 'diff_id', '3': 1, '4': 1, '5': 9, '10': 'diffId'},
    {
      '1': 'selections',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.SyncSelection',
      '10': 'selections'
    },
    {
      '1': 'direction',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.SyncDirection',
      '10': 'direction'
    },
    {'1': 'dry_run', '3': 4, '4': 1, '5': 8, '10': 'dryRun'},
    {'1': 'include_deletes', '3': 5, '4': 1, '5': 8, '10': 'includeDeletes'},
    {'1': 'confirmed', '3': 6, '4': 1, '5': 8, '10': 'confirmed'},
    {'1': 'batch_size', '3': 7, '4': 1, '5': 13, '10': 'batchSize'},
  ],
};

/// Descriptor for `ApplySyncRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List applySyncRequestDescriptor = $convert.base64Decode(
    'ChBBcHBseVN5bmNSZXF1ZXN0EhcKB2RpZmZfaWQYASABKAlSBmRpZmZJZBI6CgpzZWxlY3Rpb2'
    '5zGAIgAygLMhoucXVlcmF2dWUudjEuU3luY1NlbGVjdGlvblIKc2VsZWN0aW9ucxI4CglkaXJl'
    'Y3Rpb24YAyABKA4yGi5xdWVyYXZ1ZS52MS5TeW5jRGlyZWN0aW9uUglkaXJlY3Rpb24SFwoHZH'
    'J5X3J1bhgEIAEoCFIGZHJ5UnVuEicKD2luY2x1ZGVfZGVsZXRlcxgFIAEoCFIOaW5jbHVkZURl'
    'bGV0ZXMSHAoJY29uZmlybWVkGAYgASgIUgljb25maXJtZWQSHQoKYmF0Y2hfc2l6ZRgHIAEoDV'
    'IJYmF0Y2hTaXpl');

@$core.Deprecated('Use applySyncResponseDescriptor instead')
const ApplySyncResponse$json = {
  '1': 'ApplySyncResponse',
  '2': [
    {
      '1': 'progress',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ApplySyncProgress',
      '9': 0,
      '10': 'progress'
    },
    {
      '1': 'result',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.ApplySyncResult',
      '9': 0,
      '10': 'result'
    },
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '9': 0,
      '10': 'error'
    },
  ],
  '8': [
    {'1': 'event'},
  ],
};

/// Descriptor for `ApplySyncResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List applySyncResponseDescriptor = $convert.base64Decode(
    'ChFBcHBseVN5bmNSZXNwb25zZRI8Cghwcm9ncmVzcxgBIAEoCzIeLnF1ZXJhdnVlLnYxLkFwcG'
    'x5U3luY1Byb2dyZXNzSABSCHByb2dyZXNzEjYKBnJlc3VsdBgCIAEoCzIcLnF1ZXJhdnVlLnYx'
    'LkFwcGx5U3luY1Jlc3VsdEgAUgZyZXN1bHQSMQoFZXJyb3IYAyABKAsyGS5xdWVyYXZ1ZS52MS'
    '5Db21wYXJlRXJyb3JIAFIFZXJyb3JCBwoFZXZlbnQ=');

@$core.Deprecated('Use applySyncProgressDescriptor instead')
const ApplySyncProgress$json = {
  '1': 'ApplySyncProgress',
  '2': [
    {'1': 'committed', '3': 1, '4': 1, '5': 4, '10': 'committed'},
    {'1': 'total', '3': 2, '4': 1, '5': 4, '10': 'total'},
  ],
};

/// Descriptor for `ApplySyncProgress`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List applySyncProgressDescriptor = $convert.base64Decode(
    'ChFBcHBseVN5bmNQcm9ncmVzcxIcCgljb21taXR0ZWQYASABKARSCWNvbW1pdHRlZBIUCgV0b3'
    'RhbBgCIAEoBFIFdG90YWw=');

@$core.Deprecated('Use applySyncResultDescriptor instead')
const ApplySyncResult$json = {
  '1': 'ApplySyncResult',
  '2': [
    {'1': 'inserted', '3': 1, '4': 1, '5': 4, '10': 'inserted'},
    {'1': 'updated', '3': 2, '4': 1, '5': 4, '10': 'updated'},
    {'1': 'deleted', '3': 3, '4': 1, '5': 4, '10': 'deleted'},
    {'1': 'conflicts', '3': 4, '4': 1, '5': 4, '10': 'conflicts'},
    {
      '1': 'conflict_keys',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.KeyValues',
      '10': 'conflictKeys'
    },
  ],
};

/// Descriptor for `ApplySyncResult`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List applySyncResultDescriptor = $convert.base64Decode(
    'Cg9BcHBseVN5bmNSZXN1bHQSGgoIaW5zZXJ0ZWQYASABKARSCGluc2VydGVkEhgKB3VwZGF0ZW'
    'QYAiABKARSB3VwZGF0ZWQSGAoHZGVsZXRlZBgDIAEoBFIHZGVsZXRlZBIcCgljb25mbGljdHMY'
    'BCABKARSCWNvbmZsaWN0cxI7Cg1jb25mbGljdF9rZXlzGAUgAygLMhYucXVlcmF2dWUudjEuS2'
    'V5VmFsdWVzUgxjb25mbGljdEtleXM=');

@$core.Deprecated('Use closeDiffRequestDescriptor instead')
const CloseDiffRequest$json = {
  '1': 'CloseDiffRequest',
  '2': [
    {'1': 'diff_id', '3': 1, '4': 1, '5': 9, '10': 'diffId'},
  ],
};

/// Descriptor for `CloseDiffRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List closeDiffRequestDescriptor = $convert.base64Decode(
    'ChBDbG9zZURpZmZSZXF1ZXN0EhcKB2RpZmZfaWQYASABKAlSBmRpZmZJZA==');

@$core.Deprecated('Use closeDiffResponseDescriptor instead')
const CloseDiffResponse$json = {
  '1': 'CloseDiffResponse',
};

/// Descriptor for `CloseDiffResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List closeDiffResponseDescriptor =
    $convert.base64Decode('ChFDbG9zZURpZmZSZXNwb25zZQ==');

@$core.Deprecated('Use preflightRequestDescriptor instead')
const PreflightRequest$json = {
  '1': 'PreflightRequest',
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
      '6': '.queravue.v1.TableRef',
      '10': 'tables'
    },
    {
      '1': 'mapping',
      '3': 4,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.TablePair',
      '10': 'mapping'
    },
    {'1': 'job_id', '3': 5, '4': 1, '5': 9, '10': 'jobId'},
  ],
};

/// Descriptor for `PreflightRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List preflightRequestDescriptor = $convert.base64Decode(
    'ChBQcmVmbGlnaHRSZXF1ZXN0EjAKFHNvdXJjZV9jb25uZWN0aW9uX2lkGAEgASgJUhJzb3VyY2'
    'VDb25uZWN0aW9uSWQSMAoUdGFyZ2V0X2Nvbm5lY3Rpb25faWQYAiABKAlSEnRhcmdldENvbm5l'
    'Y3Rpb25JZBItCgZ0YWJsZXMYAyADKAsyFS5xdWVyYXZ1ZS52MS5UYWJsZVJlZlIGdGFibGVzEj'
    'AKB21hcHBpbmcYBCADKAsyFi5xdWVyYXZ1ZS52MS5UYWJsZVBhaXJSB21hcHBpbmcSFQoGam9i'
    'X2lkGAUgASgJUgVqb2JJZA==');

@$core.Deprecated('Use preflightCheckDescriptor instead')
const PreflightCheck$json = {
  '1': 'PreflightCheck',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'severity',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.PreflightSeverity',
      '10': 'severity'
    },
    {'1': 'message', '3': 3, '4': 1, '5': 9, '10': 'message'},
    {'1': 'fix', '3': 4, '4': 1, '5': 9, '10': 'fix'},
  ],
};

/// Descriptor for `PreflightCheck`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List preflightCheckDescriptor = $convert.base64Decode(
    'Cg5QcmVmbGlnaHRDaGVjaxISCgRuYW1lGAEgASgJUgRuYW1lEjoKCHNldmVyaXR5GAIgASgOMh'
    '4ucXVlcmF2dWUudjEuUHJlZmxpZ2h0U2V2ZXJpdHlSCHNldmVyaXR5EhgKB21lc3NhZ2UYAyAB'
    'KAlSB21lc3NhZ2USEAoDZml4GAQgASgJUgNmaXg=');

@$core.Deprecated('Use orphanSlotDescriptor instead')
const OrphanSlot$json = {
  '1': 'OrphanSlot',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'retained_bytes', '3': 2, '4': 1, '5': 4, '10': 'retainedBytes'},
  ],
};

/// Descriptor for `OrphanSlot`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List orphanSlotDescriptor = $convert.base64Decode(
    'CgpPcnBoYW5TbG90EhIKBG5hbWUYASABKAlSBG5hbWUSJQoOcmV0YWluZWRfYnl0ZXMYAiABKA'
    'RSDXJldGFpbmVkQnl0ZXM=');

@$core.Deprecated('Use preflightResponseDescriptor instead')
const PreflightResponse$json = {
  '1': 'PreflightResponse',
  '2': [
    {
      '1': 'checks',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.PreflightCheck',
      '10': 'checks'
    },
    {
      '1': 'orphans',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.OrphanSlot',
      '10': 'orphans'
    },
    {'1': 'will_create', '3': 3, '4': 3, '5': 9, '10': 'willCreate'},
    {
      '1': 'error',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `PreflightResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List preflightResponseDescriptor = $convert.base64Decode(
    'ChFQcmVmbGlnaHRSZXNwb25zZRIzCgZjaGVja3MYASADKAsyGy5xdWVyYXZ1ZS52MS5QcmVmbG'
    'lnaHRDaGVja1IGY2hlY2tzEjEKB29ycGhhbnMYAiADKAsyFy5xdWVyYXZ1ZS52MS5PcnBoYW5T'
    'bG90UgdvcnBoYW5zEh8KC3dpbGxfY3JlYXRlGAMgAygJUgp3aWxsQ3JlYXRlEi8KBWVycm9yGA'
    'QgASgLMhkucXVlcmF2dWUudjEuQ29tcGFyZUVycm9yUgVlcnJvcg==');

@$core.Deprecated('Use getSyncStatusRequestDescriptor instead')
const GetSyncStatusRequest$json = {
  '1': 'GetSyncStatusRequest',
  '2': [
    {'1': 'job_id', '3': 1, '4': 1, '5': 9, '10': 'jobId'},
  ],
};

/// Descriptor for `GetSyncStatusRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getSyncStatusRequestDescriptor =
    $convert.base64Decode(
        'ChRHZXRTeW5jU3RhdHVzUmVxdWVzdBIVCgZqb2JfaWQYASABKAlSBWpvYklk');

@$core.Deprecated('Use getSyncStatusResponseDescriptor instead')
const GetSyncStatusResponse$json = {
  '1': 'GetSyncStatusResponse',
  '2': [
    {
      '1': 'phase',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.SyncPhase',
      '10': 'phase'
    },
    {
      '1': 'changes_per_second',
      '3': 2,
      '4': 1,
      '5': 1,
      '10': 'changesPerSecond'
    },
    {'1': 'lag_seconds', '3': 3, '4': 1, '5': 1, '10': 'lagSeconds'},
    {'1': 'retained_bytes', '3': 4, '4': 1, '5': 4, '10': 'retainedBytes'},
    {'1': 'checkpoint', '3': 5, '4': 1, '5': 9, '10': 'checkpoint'},
    {
      '1': 'checkpoint_at',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'checkpointAt'
    },
    {'1': 'skipped_deletes', '3': 7, '4': 1, '5': 4, '10': 'skippedDeletes'},
    {'1': 'copied_rows', '3': 8, '4': 1, '5': 4, '10': 'copiedRows'},
    {'1': 'copy_total_rows', '3': 9, '4': 1, '5': 4, '10': 'copyTotalRows'},
    {
      '1': 'error',
      '3': 10,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '10': 'error'
    },
    {'1': 'holds_slot', '3': 11, '4': 1, '5': 8, '10': 'holdsSlot'},
    {'1': 'retained_unknown', '3': 12, '4': 1, '5': 8, '10': 'retainedUnknown'},
    {
      '1': 'retained_read_at',
      '3': 13,
      '4': 1,
      '5': 11,
      '6': '.google.protobuf.Timestamp',
      '10': 'retainedReadAt'
    },
  ],
};

/// Descriptor for `GetSyncStatusResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List getSyncStatusResponseDescriptor = $convert.base64Decode(
    'ChVHZXRTeW5jU3RhdHVzUmVzcG9uc2USLAoFcGhhc2UYASABKA4yFi5xdWVyYXZ1ZS52MS5TeW'
    '5jUGhhc2VSBXBoYXNlEiwKEmNoYW5nZXNfcGVyX3NlY29uZBgCIAEoAVIQY2hhbmdlc1BlclNl'
    'Y29uZBIfCgtsYWdfc2Vjb25kcxgDIAEoAVIKbGFnU2Vjb25kcxIlCg5yZXRhaW5lZF9ieXRlcx'
    'gEIAEoBFINcmV0YWluZWRCeXRlcxIeCgpjaGVja3BvaW50GAUgASgJUgpjaGVja3BvaW50Ej8K'
    'DWNoZWNrcG9pbnRfYXQYBiABKAsyGi5nb29nbGUucHJvdG9idWYuVGltZXN0YW1wUgxjaGVja3'
    'BvaW50QXQSJwoPc2tpcHBlZF9kZWxldGVzGAcgASgEUg5za2lwcGVkRGVsZXRlcxIfCgtjb3Bp'
    'ZWRfcm93cxgIIAEoBFIKY29waWVkUm93cxImCg9jb3B5X3RvdGFsX3Jvd3MYCSABKARSDWNvcH'
    'lUb3RhbFJvd3MSLwoFZXJyb3IYCiABKAsyGS5xdWVyYXZ1ZS52MS5Db21wYXJlRXJyb3JSBWVy'
    'cm9yEh0KCmhvbGRzX3Nsb3QYCyABKAhSCWhvbGRzU2xvdBIpChByZXRhaW5lZF91bmtub3duGA'
    'wgASgIUg9yZXRhaW5lZFVua25vd24SRAoQcmV0YWluZWRfcmVhZF9hdBgNIAEoCzIaLmdvb2ds'
    'ZS5wcm90b2J1Zi5UaW1lc3RhbXBSDnJldGFpbmVkUmVhZEF0');

@$core.Deprecated('Use dropSlotRequestDescriptor instead')
const DropSlotRequest$json = {
  '1': 'DropSlotRequest',
  '2': [
    {'1': 'job_id', '3': 1, '4': 1, '5': 9, '10': 'jobId'},
    {'1': 'confirmed', '3': 2, '4': 1, '5': 8, '10': 'confirmed'},
  ],
};

/// Descriptor for `DropSlotRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List dropSlotRequestDescriptor = $convert.base64Decode(
    'Cg9Ecm9wU2xvdFJlcXVlc3QSFQoGam9iX2lkGAEgASgJUgVqb2JJZBIcCgljb25maXJtZWQYAi'
    'ABKAhSCWNvbmZpcm1lZA==');

@$core.Deprecated('Use dropSlotResponseDescriptor instead')
const DropSlotResponse$json = {
  '1': 'DropSlotResponse',
  '2': [
    {'1': 'dropped', '3': 1, '4': 1, '5': 8, '10': 'dropped'},
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `DropSlotResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List dropSlotResponseDescriptor = $convert.base64Decode(
    'ChBEcm9wU2xvdFJlc3BvbnNlEhgKB2Ryb3BwZWQYASABKAhSB2Ryb3BwZWQSLwoFZXJyb3IYAi'
    'ABKAsyGS5xdWVyYXZ1ZS52MS5Db21wYXJlRXJyb3JSBWVycm9y');

@$core.Deprecated('Use dropOrphanRequestDescriptor instead')
const DropOrphanRequest$json = {
  '1': 'DropOrphanRequest',
  '2': [
    {
      '1': 'source_connection_id',
      '3': 1,
      '4': 1,
      '5': 9,
      '10': 'sourceConnectionId'
    },
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {'1': 'confirmed', '3': 3, '4': 1, '5': 8, '10': 'confirmed'},
    {
      '1': 'production_confirmed',
      '3': 4,
      '4': 1,
      '5': 8,
      '10': 'productionConfirmed'
    },
    {'1': 'source_revision', '3': 5, '4': 1, '5': 9, '10': 'sourceRevision'},
    {'1': 'forget_missing', '3': 6, '4': 1, '5': 8, '10': 'forgetMissing'},
  ],
};

/// Descriptor for `DropOrphanRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List dropOrphanRequestDescriptor = $convert.base64Decode(
    'ChFEcm9wT3JwaGFuUmVxdWVzdBIwChRzb3VyY2VfY29ubmVjdGlvbl9pZBgBIAEoCVISc291cm'
    'NlQ29ubmVjdGlvbklkEhIKBG5hbWUYAiABKAlSBG5hbWUSHAoJY29uZmlybWVkGAMgASgIUglj'
    'b25maXJtZWQSMQoUcHJvZHVjdGlvbl9jb25maXJtZWQYBCABKAhSE3Byb2R1Y3Rpb25Db25maX'
    'JtZWQSJwoPc291cmNlX3JldmlzaW9uGAUgASgJUg5zb3VyY2VSZXZpc2lvbhIlCg5mb3JnZXRf'
    'bWlzc2luZxgGIAEoCFINZm9yZ2V0TWlzc2luZw==');

@$core.Deprecated('Use dropOrphanResponseDescriptor instead')
const DropOrphanResponse$json = {
  '1': 'DropOrphanResponse',
  '2': [
    {'1': 'dropped', '3': 1, '4': 1, '5': 8, '10': 'dropped'},
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CompareError',
      '10': 'error'
    },
    {'1': 'retained_bytes', '3': 3, '4': 1, '5': 4, '10': 'retainedBytes'},
    {'1': 'production', '3': 4, '4': 1, '5': 8, '10': 'production'},
    {'1': 'source_revision', '3': 5, '4': 1, '5': 9, '10': 'sourceRevision'},
    {'1': 'missing', '3': 6, '4': 1, '5': 8, '10': 'missing'},
    {'1': 'forgotten', '3': 7, '4': 1, '5': 8, '10': 'forgotten'},
  ],
};

/// Descriptor for `DropOrphanResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List dropOrphanResponseDescriptor = $convert.base64Decode(
    'ChJEcm9wT3JwaGFuUmVzcG9uc2USGAoHZHJvcHBlZBgBIAEoCFIHZHJvcHBlZBIvCgVlcnJvch'
    'gCIAEoCzIZLnF1ZXJhdnVlLnYxLkNvbXBhcmVFcnJvclIFZXJyb3ISJQoOcmV0YWluZWRfYnl0'
    'ZXMYAyABKARSDXJldGFpbmVkQnl0ZXMSHgoKcHJvZHVjdGlvbhgEIAEoCFIKcHJvZHVjdGlvbh'
    'InCg9zb3VyY2VfcmV2aXNpb24YBSABKAlSDnNvdXJjZVJldmlzaW9uEhgKB21pc3NpbmcYBiAB'
    'KAhSB21pc3NpbmcSHAoJZm9yZ290dGVuGAcgASgIUglmb3Jnb3R0ZW4=');
