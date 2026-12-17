// This is a generated file - do not edit.
//
// Generated from queravue/v1/rbac.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// RbacErrorKind classifies an RBAC failure.
class RbacErrorKind extends $pb.ProtobufEnum {
  /// Unclassified failure.
  static const RbacErrorKind RBAC_ERROR_KIND_UNSPECIFIED =
      RbacErrorKind._(0, _omitEnumNames ? '' : 'RBAC_ERROR_KIND_UNSPECIFIED');

  /// The engine or server version has no RBAC support for this call.
  static const RbacErrorKind RBAC_ERROR_KIND_UNSUPPORTED =
      RbacErrorKind._(1, _omitEnumNames ? '' : 'RBAC_ERROR_KIND_UNSUPPORTED');

  /// The session's login lacks a privilege; hint names it.
  static const RbacErrorKind RBAC_ERROR_KIND_PERMISSION_DENIED =
      RbacErrorKind._(
          2, _omitEnumNames ? '' : 'RBAC_ERROR_KIND_PERMISSION_DENIED');

  /// The server state changed since PreviewChange, or the token is unknown or
  /// does not match the change. Preview again.
  static const RbacErrorKind RBAC_ERROR_KIND_PREVIEW_STALE =
      RbacErrorKind._(3, _omitEnumNames ? '' : 'RBAC_ERROR_KIND_PREVIEW_STALE');

  /// Production connection: nothing changed. Repeat with confirmed=true after
  /// the user agrees.
  static const RbacErrorKind RBAC_ERROR_KIND_CONFIRMATION_REQUIRED =
      RbacErrorKind._(
          4, _omitEnumNames ? '' : 'RBAC_ERROR_KIND_CONFIRMATION_REQUIRED');

  /// The change may lock the session's own login out. Nothing changed. Repeat
  /// with confirmed_self_lockout=true after the user agrees.
  static const RbacErrorKind
      RBAC_ERROR_KIND_SELF_LOCKOUT_CONFIRMATION_REQUIRED = RbacErrorKind._(
          5,
          _omitEnumNames
              ? ''
              : 'RBAC_ERROR_KIND_SELF_LOCKOUT_CONFIRMATION_REQUIRED');

  /// The target is a built-in principal and cannot be edited.
  static const RbacErrorKind RBAC_ERROR_KIND_BUILT_IN =
      RbacErrorKind._(6, _omitEnumNames ? '' : 'RBAC_ERROR_KIND_BUILT_IN');

  static const $core.List<RbacErrorKind> values = <RbacErrorKind>[
    RBAC_ERROR_KIND_UNSPECIFIED,
    RBAC_ERROR_KIND_UNSUPPORTED,
    RBAC_ERROR_KIND_PERMISSION_DENIED,
    RBAC_ERROR_KIND_PREVIEW_STALE,
    RBAC_ERROR_KIND_CONFIRMATION_REQUIRED,
    RBAC_ERROR_KIND_SELF_LOCKOUT_CONFIRMATION_REQUIRED,
    RBAC_ERROR_KIND_BUILT_IN,
  ];

  static final $core.List<RbacErrorKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 6);
  static RbacErrorKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RbacErrorKind._(super.value, super.name);
}

/// PrincipalKind says what a principal is.
class PrincipalKind extends $pb.ProtobufEnum {
  /// Unset.
  static const PrincipalKind PRINCIPAL_KIND_UNSPECIFIED =
      PrincipalKind._(0, _omitEnumNames ? '' : 'PRINCIPAL_KIND_UNSPECIFIED');

  /// Can log in.
  static const PrincipalKind PRINCIPAL_KIND_USER =
      PrincipalKind._(1, _omitEnumNames ? '' : 'PRINCIPAL_KIND_USER');

  /// Groups privileges; may also be able to log in on some engines.
  static const PrincipalKind PRINCIPAL_KIND_ROLE =
      PrincipalKind._(2, _omitEnumNames ? '' : 'PRINCIPAL_KIND_ROLE');

  static const $core.List<PrincipalKind> values = <PrincipalKind>[
    PRINCIPAL_KIND_UNSPECIFIED,
    PRINCIPAL_KIND_USER,
    PRINCIPAL_KIND_ROLE,
  ];

  static final $core.List<PrincipalKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 2);
  static PrincipalKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const PrincipalKind._(super.value, super.name);
}

/// GrantObjectKind says what a grant applies to.
class GrantObjectKind extends $pb.ProtobufEnum {
  /// Unset.
  static const GrantObjectKind GRANT_OBJECT_KIND_UNSPECIFIED =
      GrantObjectKind._(
          0, _omitEnumNames ? '' : 'GRANT_OBJECT_KIND_UNSPECIFIED');

  /// Whole server or cluster.
  static const GrantObjectKind GRANT_OBJECT_KIND_GLOBAL =
      GrantObjectKind._(1, _omitEnumNames ? '' : 'GRANT_OBJECT_KIND_GLOBAL');

  /// Database.
  static const GrantObjectKind GRANT_OBJECT_KIND_DATABASE =
      GrantObjectKind._(2, _omitEnumNames ? '' : 'GRANT_OBJECT_KIND_DATABASE');

  /// Schema.
  static const GrantObjectKind GRANT_OBJECT_KIND_SCHEMA =
      GrantObjectKind._(3, _omitEnumNames ? '' : 'GRANT_OBJECT_KIND_SCHEMA');

  /// Table or view.
  static const GrantObjectKind GRANT_OBJECT_KIND_TABLE =
      GrantObjectKind._(4, _omitEnumNames ? '' : 'GRANT_OBJECT_KIND_TABLE');

  /// Column of a table.
  static const GrantObjectKind GRANT_OBJECT_KIND_COLUMN =
      GrantObjectKind._(5, _omitEnumNames ? '' : 'GRANT_OBJECT_KIND_COLUMN');

  /// Function or procedure.
  static const GrantObjectKind GRANT_OBJECT_KIND_ROUTINE =
      GrantObjectKind._(6, _omitEnumNames ? '' : 'GRANT_OBJECT_KIND_ROUTINE');

  /// Sequence.
  static const GrantObjectKind GRANT_OBJECT_KIND_SEQUENCE =
      GrantObjectKind._(7, _omitEnumNames ? '' : 'GRANT_OBJECT_KIND_SEQUENCE');

  /// Mongo collection.
  static const GrantObjectKind GRANT_OBJECT_KIND_COLLECTION = GrantObjectKind._(
      8, _omitEnumNames ? '' : 'GRANT_OBJECT_KIND_COLLECTION');

  static const $core.List<GrantObjectKind> values = <GrantObjectKind>[
    GRANT_OBJECT_KIND_UNSPECIFIED,
    GRANT_OBJECT_KIND_GLOBAL,
    GRANT_OBJECT_KIND_DATABASE,
    GRANT_OBJECT_KIND_SCHEMA,
    GRANT_OBJECT_KIND_TABLE,
    GRANT_OBJECT_KIND_COLUMN,
    GRANT_OBJECT_KIND_ROUTINE,
    GRANT_OBJECT_KIND_SEQUENCE,
    GRANT_OBJECT_KIND_COLLECTION,
  ];

  static final $core.List<GrantObjectKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 8);
  static GrantObjectKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const GrantObjectKind._(super.value, super.name);
}

/// RbacWarningKind classifies a preview warning.
class RbacWarningKind extends $pb.ProtobufEnum {
  /// Unset.
  static const RbacWarningKind RBAC_WARNING_KIND_UNSPECIFIED =
      RbacWarningKind._(
          0, _omitEnumNames ? '' : 'RBAC_WARNING_KIND_UNSPECIFIED');

  /// The connection is flagged production; apply needs confirmed.
  static const RbacWarningKind RBAC_WARNING_KIND_PRODUCTION = RbacWarningKind._(
      1, _omitEnumNames ? '' : 'RBAC_WARNING_KIND_PRODUCTION');

  /// The change may lock the session's own login out; apply needs
  /// confirmed_self_lockout.
  static const RbacWarningKind RBAC_WARNING_KIND_SELF_LOCKOUT =
      RbacWarningKind._(
          2, _omitEnumNames ? '' : 'RBAC_WARNING_KIND_SELF_LOCKOUT');

  /// The target is built in.
  static const RbacWarningKind RBAC_WARNING_KIND_BUILT_IN =
      RbacWarningKind._(3, _omitEnumNames ? '' : 'RBAC_WARNING_KIND_BUILT_IN');

  static const $core.List<RbacWarningKind> values = <RbacWarningKind>[
    RBAC_WARNING_KIND_UNSPECIFIED,
    RBAC_WARNING_KIND_PRODUCTION,
    RBAC_WARNING_KIND_SELF_LOCKOUT,
    RBAC_WARNING_KIND_BUILT_IN,
  ];

  static final $core.List<RbacWarningKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static RbacWarningKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const RbacWarningKind._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
