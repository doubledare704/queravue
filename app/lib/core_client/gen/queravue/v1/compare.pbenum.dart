// This is a generated file - do not edit.
//
// Generated from queravue/v1/compare.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// CompareErrorKind classifies a failure of a compare or sync call.
class CompareErrorKind extends $pb.ProtobufEnum {
  /// Unclassified failure.
  static const CompareErrorKind COMPARE_ERROR_KIND_UNSPECIFIED =
      CompareErrorKind._(
          0, _omitEnumNames ? '' : 'COMPARE_ERROR_KIND_UNSPECIFIED');

  /// The request is invalid.
  static const CompareErrorKind COMPARE_ERROR_KIND_INVALID =
      CompareErrorKind._(1, _omitEnumNames ? '' : 'COMPARE_ERROR_KIND_INVALID');

  /// The engine pair or object is not supported.
  static const CompareErrorKind COMPARE_ERROR_KIND_UNSUPPORTED =
      CompareErrorKind._(
          2, _omitEnumNames ? '' : 'COMPARE_ERROR_KIND_UNSUPPORTED');

  /// A pair has no usable key.
  static const CompareErrorKind COMPARE_ERROR_KIND_KEY_MISSING =
      CompareErrorKind._(
          3, _omitEnumNames ? '' : 'COMPARE_ERROR_KIND_KEY_MISSING');

  /// Column kinds cannot meet in the canonical form.
  static const CompareErrorKind COMPARE_ERROR_KIND_TYPES_NOT_COMPARABLE =
      CompareErrorKind._(
          4, _omitEnumNames ? '' : 'COMPARE_ERROR_KIND_TYPES_NOT_COMPARABLE');

  /// A column exists on one side only and is neither mapped nor ignored.
  static const CompareErrorKind COMPARE_ERROR_KIND_UNMAPPED_COLUMNS =
      CompareErrorKind._(
          5, _omitEnumNames ? '' : 'COMPARE_ERROR_KIND_UNMAPPED_COLUMNS');

  /// The diff file would exceed its disk cap.
  static const CompareErrorKind COMPARE_ERROR_KIND_TOO_LARGE =
      CompareErrorKind._(
          6, _omitEnumNames ? '' : 'COMPARE_ERROR_KIND_TOO_LARGE');

  /// The target needs confirmation (production, deletes, view breaks).
  static const CompareErrorKind COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED =
      CompareErrorKind._(
          7, _omitEnumNames ? '' : 'COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED');

  /// A row changed since the diff; it was skipped.
  static const CompareErrorKind COMPARE_ERROR_KIND_CONFLICT =
      CompareErrorKind._(
          8, _omitEnumNames ? '' : 'COMPARE_ERROR_KIND_CONFLICT');

  /// A sync preflight check failed.
  static const CompareErrorKind COMPARE_ERROR_KIND_PREFLIGHT_FAILED =
      CompareErrorKind._(
          9, _omitEnumNames ? '' : 'COMPARE_ERROR_KIND_PREFLIGHT_FAILED');

  static const $core.List<CompareErrorKind> values = <CompareErrorKind>[
    COMPARE_ERROR_KIND_UNSPECIFIED,
    COMPARE_ERROR_KIND_INVALID,
    COMPARE_ERROR_KIND_UNSUPPORTED,
    COMPARE_ERROR_KIND_KEY_MISSING,
    COMPARE_ERROR_KIND_TYPES_NOT_COMPARABLE,
    COMPARE_ERROR_KIND_UNMAPPED_COLUMNS,
    COMPARE_ERROR_KIND_TOO_LARGE,
    COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED,
    COMPARE_ERROR_KIND_CONFLICT,
    COMPARE_ERROR_KIND_PREFLIGHT_FAILED,
  ];

  static final $core.List<CompareErrorKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 9);
  static CompareErrorKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const CompareErrorKind._(super.value, super.name);
}

/// ChangeRisk grades a schema change.
class ChangeRisk extends $pb.ProtobufEnum {
  /// Not set.
  static const ChangeRisk CHANGE_RISK_UNSPECIFIED =
      ChangeRisk._(0, _omitEnumNames ? '' : 'CHANGE_RISK_UNSPECIFIED');

  /// No data loss.
  static const ChangeRisk CHANGE_RISK_SAFE =
      ChangeRisk._(1, _omitEnumNames ? '' : 'CHANGE_RISK_SAFE');

  /// Drops data or structure.
  static const ChangeRisk CHANGE_RISK_DESTRUCTIVE =
      ChangeRisk._(2, _omitEnumNames ? '' : 'CHANGE_RISK_DESTRUCTIVE');

  /// Narrows a type and may lose values.
  static const ChangeRisk CHANGE_RISK_LOSSY =
      ChangeRisk._(3, _omitEnumNames ? '' : 'CHANGE_RISK_LOSSY');

  /// Cannot be compared or migrated; see reason.
  static const ChangeRisk CHANGE_RISK_UNSUPPORTED =
      ChangeRisk._(4, _omitEnumNames ? '' : 'CHANGE_RISK_UNSUPPORTED');

  static const $core.List<ChangeRisk> values = <ChangeRisk>[
    CHANGE_RISK_UNSPECIFIED,
    CHANGE_RISK_SAFE,
    CHANGE_RISK_DESTRUCTIVE,
    CHANGE_RISK_LOSSY,
    CHANGE_RISK_UNSUPPORTED,
  ];

  static final $core.List<ChangeRisk?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static ChangeRisk? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ChangeRisk._(super.value, super.name);
}

/// MigrationDirection says which side is changed.
class MigrationDirection extends $pb.ProtobufEnum {
  /// Not set; means source to target.
  static const MigrationDirection MIGRATION_DIRECTION_UNSPECIFIED =
      MigrationDirection._(
          0, _omitEnumNames ? '' : 'MIGRATION_DIRECTION_UNSPECIFIED');

  /// Source to target.
  static const MigrationDirection MIGRATION_DIRECTION_SOURCE_TO_TARGET =
      MigrationDirection._(
          1, _omitEnumNames ? '' : 'MIGRATION_DIRECTION_SOURCE_TO_TARGET');

  /// Target to source.
  static const MigrationDirection MIGRATION_DIRECTION_TARGET_TO_SOURCE =
      MigrationDirection._(
          2, _omitEnumNames ? '' : 'MIGRATION_DIRECTION_TARGET_TO_SOURCE');

  static const $core.List<MigrationDirection> values = <MigrationDirection>[
    MIGRATION_DIRECTION_UNSPECIFIED,
    MIGRATION_DIRECTION_SOURCE_TO_TARGET,
    MIGRATION_DIRECTION_TARGET_TO_SOURCE,
  ];

  static final $core.List<MigrationDirection?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static MigrationDirection? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const MigrationDirection._(super.value, super.name);
}

/// DiffRowKind filters diff rows.
class DiffRowKind extends $pb.ProtobufEnum {
  /// Any kind.
  static const DiffRowKind DIFF_ROW_KIND_UNSPECIFIED =
      DiffRowKind._(0, _omitEnumNames ? '' : 'DIFF_ROW_KIND_UNSPECIFIED');

  /// Only on the source.
  static const DiffRowKind DIFF_ROW_KIND_ONLY_SOURCE =
      DiffRowKind._(1, _omitEnumNames ? '' : 'DIFF_ROW_KIND_ONLY_SOURCE');

  /// Only on the target.
  static const DiffRowKind DIFF_ROW_KIND_ONLY_TARGET =
      DiffRowKind._(2, _omitEnumNames ? '' : 'DIFF_ROW_KIND_ONLY_TARGET');

  /// Different hashes.
  static const DiffRowKind DIFF_ROW_KIND_CHANGED =
      DiffRowKind._(3, _omitEnumNames ? '' : 'DIFF_ROW_KIND_CHANGED');

  static const $core.List<DiffRowKind> values = <DiffRowKind>[
    DIFF_ROW_KIND_UNSPECIFIED,
    DIFF_ROW_KIND_ONLY_SOURCE,
    DIFF_ROW_KIND_ONLY_TARGET,
    DIFF_ROW_KIND_CHANGED,
  ];

  static final $core.List<DiffRowKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static DiffRowKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const DiffRowKind._(super.value, super.name);
}

/// SyncDirection says which side is changed.
class SyncDirection extends $pb.ProtobufEnum {
  /// Not set; means source to target.
  static const SyncDirection SYNC_DIRECTION_UNSPECIFIED =
      SyncDirection._(0, _omitEnumNames ? '' : 'SYNC_DIRECTION_UNSPECIFIED');

  /// Source to target.
  static const SyncDirection SYNC_DIRECTION_SOURCE_TO_TARGET = SyncDirection._(
      1, _omitEnumNames ? '' : 'SYNC_DIRECTION_SOURCE_TO_TARGET');

  /// Target to source.
  static const SyncDirection SYNC_DIRECTION_TARGET_TO_SOURCE = SyncDirection._(
      2, _omitEnumNames ? '' : 'SYNC_DIRECTION_TARGET_TO_SOURCE');

  static const $core.List<SyncDirection> values = <SyncDirection>[
    SYNC_DIRECTION_UNSPECIFIED,
    SYNC_DIRECTION_SOURCE_TO_TARGET,
    SYNC_DIRECTION_TARGET_TO_SOURCE,
  ];

  static final $core.List<SyncDirection?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static SyncDirection? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SyncDirection._(super.value, super.name);
}

/// PreflightSeverity grades a check.
class PreflightSeverity extends $pb.ProtobufEnum {
  /// Not set.
  static const PreflightSeverity PREFLIGHT_SEVERITY_UNSPECIFIED =
      PreflightSeverity._(
          0, _omitEnumNames ? '' : 'PREFLIGHT_SEVERITY_UNSPECIFIED');

  /// Passed.
  static const PreflightSeverity PREFLIGHT_SEVERITY_OK =
      PreflightSeverity._(1, _omitEnumNames ? '' : 'PREFLIGHT_SEVERITY_OK');

  /// Passed with a warning.
  static const PreflightSeverity PREFLIGHT_SEVERITY_WARNING =
      PreflightSeverity._(
          2, _omitEnumNames ? '' : 'PREFLIGHT_SEVERITY_WARNING');

  /// Failed; the sync cannot start.
  static const PreflightSeverity PREFLIGHT_SEVERITY_FAILED =
      PreflightSeverity._(3, _omitEnumNames ? '' : 'PREFLIGHT_SEVERITY_FAILED');

  static const $core.List<PreflightSeverity> values = <PreflightSeverity>[
    PREFLIGHT_SEVERITY_UNSPECIFIED,
    PREFLIGHT_SEVERITY_OK,
    PREFLIGHT_SEVERITY_WARNING,
    PREFLIGHT_SEVERITY_FAILED,
  ];

  static final $core.List<PreflightSeverity?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static PreflightSeverity? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const PreflightSeverity._(super.value, super.name);
}

/// SyncPhase is where a sync job is.
class SyncPhase extends $pb.ProtobufEnum {
  /// Not set.
  static const SyncPhase SYNC_PHASE_UNSPECIFIED =
      SyncPhase._(0, _omitEnumNames ? '' : 'SYNC_PHASE_UNSPECIFIED');

  /// Checking the source and target.
  static const SyncPhase SYNC_PHASE_PREFLIGHT =
      SyncPhase._(1, _omitEnumNames ? '' : 'SYNC_PHASE_PREFLIGHT');

  /// Copying existing rows.
  static const SyncPhase SYNC_PHASE_COPYING =
      SyncPhase._(2, _omitEnumNames ? '' : 'SYNC_PHASE_COPYING');

  /// Following changes.
  static const SyncPhase SYNC_PHASE_STREAMING =
      SyncPhase._(3, _omitEnumNames ? '' : 'SYNC_PHASE_STREAMING');

  /// Paused, for example by the lag guard.
  static const SyncPhase SYNC_PHASE_PAUSED =
      SyncPhase._(4, _omitEnumNames ? '' : 'SYNC_PHASE_PAUSED');

  /// Stopped until the user acts.
  static const SyncPhase SYNC_PHASE_NEEDS_ATTENTION =
      SyncPhase._(5, _omitEnumNames ? '' : 'SYNC_PHASE_NEEDS_ATTENTION');

  static const $core.List<SyncPhase> values = <SyncPhase>[
    SYNC_PHASE_UNSPECIFIED,
    SYNC_PHASE_PREFLIGHT,
    SYNC_PHASE_COPYING,
    SYNC_PHASE_STREAMING,
    SYNC_PHASE_PAUSED,
    SYNC_PHASE_NEEDS_ATTENTION,
  ];

  static final $core.List<SyncPhase?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 5);
  static SyncPhase? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const SyncPhase._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
