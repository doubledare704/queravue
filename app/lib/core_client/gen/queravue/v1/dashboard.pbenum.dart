// This is a generated file - do not edit.
//
// Generated from queravue/v1/dashboard.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// DashboardErrorKind classifies a dashboard failure.
class DashboardErrorKind extends $pb.ProtobufEnum {
  /// Unclassified failure.
  static const DashboardErrorKind DASHBOARD_ERROR_KIND_UNSPECIFIED =
      DashboardErrorKind._(
          0, _omitEnumNames ? '' : 'DASHBOARD_ERROR_KIND_UNSPECIFIED');

  /// The tile query is not provably a single read statement.
  static const DashboardErrorKind DASHBOARD_ERROR_KIND_NOT_READ_ONLY =
      DashboardErrorKind._(
          1, _omitEnumNames ? '' : 'DASHBOARD_ERROR_KIND_NOT_READ_ONLY');

  /// The file is over 256 KiB.
  static const DashboardErrorKind DASHBOARD_ERROR_KIND_TOO_LARGE =
      DashboardErrorKind._(
          2, _omitEnumNames ? '' : 'DASHBOARD_ERROR_KIND_TOO_LARGE');

  /// The file changed on disk since it was loaded. current_hash holds the
  /// hash of the file as it is now.
  static const DashboardErrorKind DASHBOARD_ERROR_KIND_CONFLICT =
      DashboardErrorKind._(
          3, _omitEnumNames ? '' : 'DASHBOARD_ERROR_KIND_CONFLICT');

  /// The connection's engine, or the source type, cannot back a tile.
  static const DashboardErrorKind DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE =
      DashboardErrorKind._(
          4, _omitEnumNames ? '' : 'DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE');

  /// The tile's connection id or name does not exist on this machine.
  static const DashboardErrorKind DASHBOARD_ERROR_KIND_CONNECTION_NOT_FOUND =
      DashboardErrorKind._(
          5, _omitEnumNames ? '' : 'DASHBOARD_ERROR_KIND_CONNECTION_NOT_FOUND');

  /// The file's format_version is newer than this core knows.
  static const DashboardErrorKind DASHBOARD_ERROR_KIND_UNSUPPORTED_VERSION =
      DashboardErrorKind._(
          6, _omitEnumNames ? '' : 'DASHBOARD_ERROR_KIND_UNSUPPORTED_VERSION');

  /// The dashboard breaks the schema or a limit; message names the field.
  static const DashboardErrorKind DASHBOARD_ERROR_KIND_INVALID =
      DashboardErrorKind._(
          7, _omitEnumNames ? '' : 'DASHBOARD_ERROR_KIND_INVALID');

  /// The dashboard file, its root or the tile's saved query does not exist.
  static const DashboardErrorKind DASHBOARD_ERROR_KIND_NOT_FOUND =
      DashboardErrorKind._(
          8, _omitEnumNames ? '' : 'DASHBOARD_ERROR_KIND_NOT_FOUND');

  /// The tile query ran past its timeout and was cancelled.
  static const DashboardErrorKind DASHBOARD_ERROR_KIND_TIMEOUT =
      DashboardErrorKind._(
          9, _omitEnumNames ? '' : 'DASHBOARD_ERROR_KIND_TIMEOUT');

  /// The database rejected the tile query.
  static const DashboardErrorKind DASHBOARD_ERROR_KIND_QUERY_FAILED =
      DashboardErrorKind._(
          10, _omitEnumNames ? '' : 'DASHBOARD_ERROR_KIND_QUERY_FAILED');

  /// The tile is on a production connection whose engine cannot enforce a
  /// read-only context and whose account is not verified read-only.
  static const DashboardErrorKind DASHBOARD_ERROR_KIND_READ_ONLY_UNAVAILABLE =
      DashboardErrorKind._(11,
          _omitEnumNames ? '' : 'DASHBOARD_ERROR_KIND_READ_ONLY_UNAVAILABLE');

  static const $core.List<DashboardErrorKind> values = <DashboardErrorKind>[
    DASHBOARD_ERROR_KIND_UNSPECIFIED,
    DASHBOARD_ERROR_KIND_NOT_READ_ONLY,
    DASHBOARD_ERROR_KIND_TOO_LARGE,
    DASHBOARD_ERROR_KIND_CONFLICT,
    DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE,
    DASHBOARD_ERROR_KIND_CONNECTION_NOT_FOUND,
    DASHBOARD_ERROR_KIND_UNSUPPORTED_VERSION,
    DASHBOARD_ERROR_KIND_INVALID,
    DASHBOARD_ERROR_KIND_NOT_FOUND,
    DASHBOARD_ERROR_KIND_TIMEOUT,
    DASHBOARD_ERROR_KIND_QUERY_FAILED,
    DASHBOARD_ERROR_KIND_READ_ONLY_UNAVAILABLE,
  ];

  static final $core.List<DashboardErrorKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 11);
  static DashboardErrorKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const DashboardErrorKind._(super.value, super.name);
}

/// BarOrientation says which way bars grow.
class BarOrientation extends $pb.ProtobufEnum {
  /// Vertical.
  static const BarOrientation BAR_ORIENTATION_UNSPECIFIED =
      BarOrientation._(0, _omitEnumNames ? '' : 'BAR_ORIENTATION_UNSPECIFIED');

  /// Bars grow upward.
  static const BarOrientation BAR_ORIENTATION_VERTICAL =
      BarOrientation._(1, _omitEnumNames ? '' : 'BAR_ORIENTATION_VERTICAL');

  /// Bars grow to the right.
  static const BarOrientation BAR_ORIENTATION_HORIZONTAL =
      BarOrientation._(2, _omitEnumNames ? '' : 'BAR_ORIENTATION_HORIZONTAL');

  static const $core.List<BarOrientation> values = <BarOrientation>[
    BAR_ORIENTATION_UNSPECIFIED,
    BAR_ORIENTATION_VERTICAL,
    BAR_ORIENTATION_HORIZONTAL,
  ];

  static final $core.List<BarOrientation?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static BarOrientation? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const BarOrientation._(super.value, super.name);
}

/// BarMode says how several value columns share a category.
class BarMode extends $pb.ProtobufEnum {
  /// Grouped.
  static const BarMode BAR_MODE_UNSPECIFIED =
      BarMode._(0, _omitEnumNames ? '' : 'BAR_MODE_UNSPECIFIED');

  /// Side by side.
  static const BarMode BAR_MODE_GROUPED =
      BarMode._(1, _omitEnumNames ? '' : 'BAR_MODE_GROUPED');

  /// On top of each other.
  static const BarMode BAR_MODE_STACKED =
      BarMode._(2, _omitEnumNames ? '' : 'BAR_MODE_STACKED');

  static const $core.List<BarMode> values = <BarMode>[
    BAR_MODE_UNSPECIFIED,
    BAR_MODE_GROUPED,
    BAR_MODE_STACKED,
  ];

  static final $core.List<BarMode?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static BarMode? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const BarMode._(super.value, super.name);
}

/// ThresholdTone is the colour a KPI takes past a threshold.
class ThresholdTone extends $pb.ProtobufEnum {
  /// Neutral.
  static const ThresholdTone THRESHOLD_TONE_UNSPECIFIED =
      ThresholdTone._(0, _omitEnumNames ? '' : 'THRESHOLD_TONE_UNSPECIFIED');

  /// Good.
  static const ThresholdTone THRESHOLD_TONE_POSITIVE =
      ThresholdTone._(1, _omitEnumNames ? '' : 'THRESHOLD_TONE_POSITIVE');

  /// Needs attention.
  static const ThresholdTone THRESHOLD_TONE_WARNING =
      ThresholdTone._(2, _omitEnumNames ? '' : 'THRESHOLD_TONE_WARNING');

  /// Bad.
  static const ThresholdTone THRESHOLD_TONE_CRITICAL =
      ThresholdTone._(3, _omitEnumNames ? '' : 'THRESHOLD_TONE_CRITICAL');

  static const $core.List<ThresholdTone> values = <ThresholdTone>[
    THRESHOLD_TONE_UNSPECIFIED,
    THRESHOLD_TONE_POSITIVE,
    THRESHOLD_TONE_WARNING,
    THRESHOLD_TONE_CRITICAL,
  ];

  static final $core.List<ThresholdTone?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static ThresholdTone? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ThresholdTone._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
