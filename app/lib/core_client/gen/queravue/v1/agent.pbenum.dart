// This is a generated file - do not edit.
//
// Generated from queravue/v1/agent.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

/// ServiceManagerState is the registration of the agent with the OS.
class ServiceManagerState extends $pb.ProtobufEnum {
  /// Not set.
  static const ServiceManagerState SERVICE_MANAGER_STATE_UNSPECIFIED =
      ServiceManagerState._(
          0, _omitEnumNames ? '' : 'SERVICE_MANAGER_STATE_UNSPECIFIED');

  /// Not registered.
  static const ServiceManagerState SERVICE_MANAGER_STATE_NOT_REGISTERED =
      ServiceManagerState._(
          1, _omitEnumNames ? '' : 'SERVICE_MANAGER_STATE_NOT_REGISTERED');

  /// Registered and loaded.
  static const ServiceManagerState SERVICE_MANAGER_STATE_REGISTERED =
      ServiceManagerState._(
          2, _omitEnumNames ? '' : 'SERVICE_MANAGER_STATE_REGISTERED');

  /// Registered, but the binary it points at is missing.
  static const ServiceManagerState SERVICE_MANAGER_STATE_BINARY_MISSING =
      ServiceManagerState._(
          3, _omitEnumNames ? '' : 'SERVICE_MANAGER_STATE_BINARY_MISSING');

  static const $core.List<ServiceManagerState> values = <ServiceManagerState>[
    SERVICE_MANAGER_STATE_UNSPECIFIED,
    SERVICE_MANAGER_STATE_NOT_REGISTERED,
    SERVICE_MANAGER_STATE_REGISTERED,
    SERVICE_MANAGER_STATE_BINARY_MISSING,
  ];

  static final $core.List<ServiceManagerState?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static ServiceManagerState? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const ServiceManagerState._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
