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

import 'rbac.pbenum.dart';

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'rbac.pbenum.dart';

/// RbacError describes why an RBAC call did not complete.
class RbacError extends $pb.GeneratedMessage {
  factory RbacError({
    RbacErrorKind? kind,
    $core.String? message,
    $core.String? hint,
  }) {
    final result = create();
    if (kind != null) result.kind = kind;
    if (message != null) result.message = message;
    if (hint != null) result.hint = hint;
    return result;
  }

  RbacError._();

  factory RbacError.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RbacError.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RbacError',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<RbacErrorKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: RbacErrorKind.values)
    ..aOS(2, _omitFieldNames ? '' : 'message')
    ..aOS(3, _omitFieldNames ? '' : 'hint')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RbacError clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RbacError copyWith(void Function(RbacError) updates) =>
      super.copyWith((message) => updates(message as RbacError)) as RbacError;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RbacError create() => RbacError._();
  @$core.override
  RbacError createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RbacError getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<RbacError>(create);
  static RbacError? _defaultInstance;

  /// Failure class.
  @$pb.TagNumber(1)
  RbacErrorKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(RbacErrorKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  /// Human-readable detail, safe to show. Never contains a password.
  @$pb.TagNumber(2)
  $core.String get message => $_getSZ(1);
  @$pb.TagNumber(2)
  set message($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessage() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessage() => $_clearField(2);

  /// For PERMISSION_DENIED: the privilege or role that fixes it.
  @$pb.TagNumber(3)
  $core.String get hint => $_getSZ(2);
  @$pb.TagNumber(3)
  set hint($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasHint() => $_has(2);
  @$pb.TagNumber(3)
  void clearHint() => $_clearField(3);
}

/// PrincipalRef names one principal.
class PrincipalRef extends $pb.GeneratedMessage {
  factory PrincipalRef({
    $core.String? name,
    $core.String? host,
    $core.String? database,
  }) {
    final result = create();
    if (name != null) result.name = name;
    if (host != null) result.host = host;
    if (database != null) result.database = database;
    return result;
  }

  PrincipalRef._();

  factory PrincipalRef.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PrincipalRef.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PrincipalRef',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'name')
    ..aOS(2, _omitFieldNames ? '' : 'host')
    ..aOS(3, _omitFieldNames ? '' : 'database')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PrincipalRef clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PrincipalRef copyWith(void Function(PrincipalRef) updates) =>
      super.copyWith((message) => updates(message as PrincipalRef))
          as PrincipalRef;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PrincipalRef create() => PrincipalRef._();
  @$core.override
  PrincipalRef createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PrincipalRef getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PrincipalRef>(create);
  static PrincipalRef? _defaultInstance;

  /// User or role name.
  @$pb.TagNumber(1)
  $core.String get name => $_getSZ(0);
  @$pb.TagNumber(1)
  set name($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasName() => $_has(0);
  @$pb.TagNumber(1)
  void clearName() => $_clearField(1);

  /// MySQL and MariaDB host pattern, for example "%"; empty elsewhere.
  @$pb.TagNumber(2)
  $core.String get host => $_getSZ(1);
  @$pb.TagNumber(2)
  set host($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasHost() => $_has(1);
  @$pb.TagNumber(2)
  void clearHost() => $_clearField(2);

  /// Mongo authentication database; empty elsewhere.
  @$pb.TagNumber(3)
  $core.String get database => $_getSZ(2);
  @$pb.TagNumber(3)
  set database($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasDatabase() => $_has(2);
  @$pb.TagNumber(3)
  void clearDatabase() => $_clearField(3);
}

/// PrincipalAttribute is one engine-specific attribute.
class PrincipalAttribute extends $pb.GeneratedMessage {
  factory PrincipalAttribute({
    $core.String? key,
    $core.String? value,
  }) {
    final result = create();
    if (key != null) result.key = key;
    if (value != null) result.value = value;
    return result;
  }

  PrincipalAttribute._();

  factory PrincipalAttribute.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PrincipalAttribute.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PrincipalAttribute',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'key')
    ..aOS(2, _omitFieldNames ? '' : 'value')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PrincipalAttribute clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PrincipalAttribute copyWith(void Function(PrincipalAttribute) updates) =>
      super.copyWith((message) => updates(message as PrincipalAttribute))
          as PrincipalAttribute;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PrincipalAttribute create() => PrincipalAttribute._();
  @$core.override
  PrincipalAttribute createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PrincipalAttribute getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PrincipalAttribute>(create);
  static PrincipalAttribute? _defaultInstance;

  /// Stable key, for example "login", "superuser", "connection_limit",
  /// "valid_until", "account_locked".
  @$pb.TagNumber(1)
  $core.String get key => $_getSZ(0);
  @$pb.TagNumber(1)
  set key($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasKey() => $_has(0);
  @$pb.TagNumber(1)
  void clearKey() => $_clearField(1);

  /// Value as text.
  @$pb.TagNumber(2)
  $core.String get value => $_getSZ(1);
  @$pb.TagNumber(2)
  set value($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasValue() => $_has(1);
  @$pb.TagNumber(2)
  void clearValue() => $_clearField(2);
}

/// Principal is a user or role.
class Principal extends $pb.GeneratedMessage {
  factory Principal({
    PrincipalRef? ref,
    PrincipalKind? kind,
    $core.bool? builtIn,
    $core.bool? isSessionLogin,
    $core.Iterable<PrincipalAttribute>? attributes,
  }) {
    final result = create();
    if (ref != null) result.ref = ref;
    if (kind != null) result.kind = kind;
    if (builtIn != null) result.builtIn = builtIn;
    if (isSessionLogin != null) result.isSessionLogin = isSessionLogin;
    if (attributes != null) result.attributes.addAll(attributes);
    return result;
  }

  Principal._();

  factory Principal.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Principal.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Principal',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<PrincipalRef>(1, _omitFieldNames ? '' : 'ref',
        subBuilder: PrincipalRef.create)
    ..aE<PrincipalKind>(2, _omitFieldNames ? '' : 'kind',
        enumValues: PrincipalKind.values)
    ..aOB(3, _omitFieldNames ? '' : 'builtIn')
    ..aOB(4, _omitFieldNames ? '' : 'isSessionLogin')
    ..pPM<PrincipalAttribute>(5, _omitFieldNames ? '' : 'attributes',
        subBuilder: PrincipalAttribute.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Principal clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Principal copyWith(void Function(Principal) updates) =>
      super.copyWith((message) => updates(message as Principal)) as Principal;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Principal create() => Principal._();
  @$core.override
  Principal createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Principal getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Principal>(create);
  static Principal? _defaultInstance;

  /// Identity.
  @$pb.TagNumber(1)
  PrincipalRef get ref => $_getN(0);
  @$pb.TagNumber(1)
  set ref(PrincipalRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRef() => $_has(0);
  @$pb.TagNumber(1)
  void clearRef() => $_clearField(1);
  @$pb.TagNumber(1)
  PrincipalRef ensureRef() => $_ensure(0);

  /// User or role.
  @$pb.TagNumber(2)
  PrincipalKind get kind => $_getN(1);
  @$pb.TagNumber(2)
  set kind(PrincipalKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);

  /// True for system principals (pg_*, mysql.*, Mongo built-in roles). They
  /// are listed, grouped and locked.
  @$pb.TagNumber(3)
  $core.bool get builtIn => $_getBF(2);
  @$pb.TagNumber(3)
  set builtIn($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasBuiltIn() => $_has(2);
  @$pb.TagNumber(3)
  void clearBuiltIn() => $_clearField(3);

  /// True for the login the session is connected as.
  @$pb.TagNumber(4)
  $core.bool get isSessionLogin => $_getBF(3);
  @$pb.TagNumber(4)
  set isSessionLogin($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasIsSessionLogin() => $_has(3);
  @$pb.TagNumber(4)
  void clearIsSessionLogin() => $_clearField(4);

  /// Attributes in display order.
  @$pb.TagNumber(5)
  $pb.PbList<PrincipalAttribute> get attributes => $_getList(4);
}

/// Membership says a principal is a member of a role.
class Membership extends $pb.GeneratedMessage {
  factory Membership({
    PrincipalRef? role,
    $core.bool? adminOption,
    $core.bool? inherit,
  }) {
    final result = create();
    if (role != null) result.role = role;
    if (adminOption != null) result.adminOption = adminOption;
    if (inherit != null) result.inherit = inherit;
    return result;
  }

  Membership._();

  factory Membership.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Membership.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Membership',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<PrincipalRef>(1, _omitFieldNames ? '' : 'role',
        subBuilder: PrincipalRef.create)
    ..aOB(2, _omitFieldNames ? '' : 'adminOption')
    ..aOB(3, _omitFieldNames ? '' : 'inherit')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Membership clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Membership copyWith(void Function(Membership) updates) =>
      super.copyWith((message) => updates(message as Membership)) as Membership;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Membership create() => Membership._();
  @$core.override
  Membership createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Membership getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<Membership>(create);
  static Membership? _defaultInstance;

  /// The role granted.
  @$pb.TagNumber(1)
  PrincipalRef get role => $_getN(0);
  @$pb.TagNumber(1)
  set role(PrincipalRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRole() => $_has(0);
  @$pb.TagNumber(1)
  void clearRole() => $_clearField(1);
  @$pb.TagNumber(1)
  PrincipalRef ensureRole() => $_ensure(0);

  /// Member may grant the role on.
  @$pb.TagNumber(2)
  $core.bool get adminOption => $_getBF(1);
  @$pb.TagNumber(2)
  set adminOption($core.bool value) => $_setBool(1, value);
  @$pb.TagNumber(2)
  $core.bool hasAdminOption() => $_has(1);
  @$pb.TagNumber(2)
  void clearAdminOption() => $_clearField(2);

  /// Member inherits the role's privileges automatically.
  @$pb.TagNumber(3)
  $core.bool get inherit => $_getBF(2);
  @$pb.TagNumber(3)
  set inherit($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasInherit() => $_has(2);
  @$pb.TagNumber(3)
  void clearInherit() => $_clearField(3);
}

/// GrantObject names what a grant applies to.
class GrantObject extends $pb.GeneratedMessage {
  factory GrantObject({
    GrantObjectKind? kind,
    $core.Iterable<$core.String>? path,
  }) {
    final result = create();
    if (kind != null) result.kind = kind;
    if (path != null) result.path.addAll(path);
    return result;
  }

  GrantObject._();

  factory GrantObject.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GrantObject.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GrantObject',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<GrantObjectKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: GrantObjectKind.values)
    ..pPS(2, _omitFieldNames ? '' : 'path')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GrantObject clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GrantObject copyWith(void Function(GrantObject) updates) =>
      super.copyWith((message) => updates(message as GrantObject))
          as GrantObject;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GrantObject create() => GrantObject._();
  @$core.override
  GrantObject createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GrantObject getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GrantObject>(create);
  static GrantObject? _defaultInstance;

  /// Object type.
  @$pb.TagNumber(1)
  GrantObjectKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(GrantObjectKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  /// Qualified path, outermost first, for example ["public", "orders"] or
  /// ["shop", "orders", "total"] for a column. Empty for GLOBAL.
  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get path => $_getList(1);
}

/// Grant gives one principal privileges on one object.
class Grant extends $pb.GeneratedMessage {
  factory Grant({
    PrincipalRef? grantee,
    GrantObject? object,
    $core.Iterable<$core.String>? privileges,
    $core.bool? grantOption,
    PrincipalRef? inheritedFrom,
  }) {
    final result = create();
    if (grantee != null) result.grantee = grantee;
    if (object != null) result.object = object;
    if (privileges != null) result.privileges.addAll(privileges);
    if (grantOption != null) result.grantOption = grantOption;
    if (inheritedFrom != null) result.inheritedFrom = inheritedFrom;
    return result;
  }

  Grant._();

  factory Grant.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory Grant.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'Grant',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<PrincipalRef>(1, _omitFieldNames ? '' : 'grantee',
        subBuilder: PrincipalRef.create)
    ..aOM<GrantObject>(2, _omitFieldNames ? '' : 'object',
        subBuilder: GrantObject.create)
    ..pPS(3, _omitFieldNames ? '' : 'privileges')
    ..aOB(4, _omitFieldNames ? '' : 'grantOption')
    ..aOM<PrincipalRef>(5, _omitFieldNames ? '' : 'inheritedFrom',
        subBuilder: PrincipalRef.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Grant clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  Grant copyWith(void Function(Grant) updates) =>
      super.copyWith((message) => updates(message as Grant)) as Grant;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static Grant create() => Grant._();
  @$core.override
  Grant createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static Grant getDefault() =>
      _defaultInstance ??= $pb.GeneratedMessage.$_defaultFor<Grant>(create);
  static Grant? _defaultInstance;

  /// Who holds the privileges.
  @$pb.TagNumber(1)
  PrincipalRef get grantee => $_getN(0);
  @$pb.TagNumber(1)
  set grantee(PrincipalRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGrantee() => $_has(0);
  @$pb.TagNumber(1)
  void clearGrantee() => $_clearField(1);
  @$pb.TagNumber(1)
  PrincipalRef ensureGrantee() => $_ensure(0);

  /// What they apply to.
  @$pb.TagNumber(2)
  GrantObject get object => $_getN(1);
  @$pb.TagNumber(2)
  set object(GrantObject value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasObject() => $_has(1);
  @$pb.TagNumber(2)
  void clearObject() => $_clearField(2);
  @$pb.TagNumber(2)
  GrantObject ensureObject() => $_ensure(1);

  /// Privilege names as the engine spells them, for example "SELECT".
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get privileges => $_getList(2);

  /// Grantee may pass the privileges on.
  @$pb.TagNumber(4)
  $core.bool get grantOption => $_getBF(3);
  @$pb.TagNumber(4)
  set grantOption($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasGrantOption() => $_has(3);
  @$pb.TagNumber(4)
  void clearGrantOption() => $_clearField(4);

  /// Set when the grant is effective through a role; empty when direct.
  @$pb.TagNumber(5)
  PrincipalRef get inheritedFrom => $_getN(4);
  @$pb.TagNumber(5)
  set inheritedFrom(PrincipalRef value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasInheritedFrom() => $_has(4);
  @$pb.TagNumber(5)
  void clearInheritedFrom() => $_clearField(5);
  @$pb.TagNumber(5)
  PrincipalRef ensureInheritedFrom() => $_ensure(4);
}

/// ListPrincipalsRequest pages principals.
class ListPrincipalsRequest extends $pb.GeneratedMessage {
  factory ListPrincipalsRequest({
    $core.String? sessionId,
    $core.String? search,
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    if (search != null) result.search = search;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListPrincipalsRequest._();

  factory ListPrincipalsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListPrincipalsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListPrincipalsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..aOS(2, _omitFieldNames ? '' : 'search')
    ..aI(3, _omitFieldNames ? '' : 'pageSize', fieldType: $pb.PbFieldType.OU3)
    ..aOS(4, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListPrincipalsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListPrincipalsRequest copyWith(
          void Function(ListPrincipalsRequest) updates) =>
      super.copyWith((message) => updates(message as ListPrincipalsRequest))
          as ListPrincipalsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListPrincipalsRequest create() => ListPrincipalsRequest._();
  @$core.override
  ListPrincipalsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListPrincipalsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListPrincipalsRequest>(create);
  static ListPrincipalsRequest? _defaultInstance;

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);

  /// Case-insensitive name filter; empty matches all.
  @$pb.TagNumber(2)
  $core.String get search => $_getSZ(1);
  @$pb.TagNumber(2)
  set search($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasSearch() => $_has(1);
  @$pb.TagNumber(2)
  void clearSearch() => $_clearField(2);

  /// Page size; 0 means 500, larger values are capped at 500.
  @$pb.TagNumber(3)
  $core.int get pageSize => $_getIZ(2);
  @$pb.TagNumber(3)
  set pageSize($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasPageSize() => $_has(2);
  @$pb.TagNumber(3)
  void clearPageSize() => $_clearField(3);

  /// next_page_token of the previous response; empty for the first page.
  @$pb.TagNumber(4)
  $core.String get pageToken => $_getSZ(3);
  @$pb.TagNumber(4)
  set pageToken($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPageToken() => $_has(3);
  @$pb.TagNumber(4)
  void clearPageToken() => $_clearField(4);
}

/// ListPrincipalsResponse is one page of principals.
class ListPrincipalsResponse extends $pb.GeneratedMessage {
  factory ListPrincipalsResponse({
    $core.Iterable<Principal>? principals,
    $core.String? nextPageToken,
    RbacError? error,
  }) {
    final result = create();
    if (principals != null) result.principals.addAll(principals);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    if (error != null) result.error = error;
    return result;
  }

  ListPrincipalsResponse._();

  factory ListPrincipalsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListPrincipalsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListPrincipalsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<Principal>(1, _omitFieldNames ? '' : 'principals',
        subBuilder: Principal.create)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..aOM<RbacError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: RbacError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListPrincipalsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListPrincipalsResponse copyWith(
          void Function(ListPrincipalsResponse) updates) =>
      super.copyWith((message) => updates(message as ListPrincipalsResponse))
          as ListPrincipalsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListPrincipalsResponse create() => ListPrincipalsResponse._();
  @$core.override
  ListPrincipalsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListPrincipalsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListPrincipalsResponse>(create);
  static ListPrincipalsResponse? _defaultInstance;

  /// Principals ordered by name.
  @$pb.TagNumber(1)
  $pb.PbList<Principal> get principals => $_getList(0);

  /// Empty on the last page.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);

  /// Set when the call failed.
  @$pb.TagNumber(3)
  RbacError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(RbacError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  RbacError ensureError() => $_ensure(2);
}

/// DescribePrincipalRequest names the principal.
class DescribePrincipalRequest extends $pb.GeneratedMessage {
  factory DescribePrincipalRequest({
    $core.String? sessionId,
    PrincipalRef? ref,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    if (ref != null) result.ref = ref;
    return result;
  }

  DescribePrincipalRequest._();

  factory DescribePrincipalRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DescribePrincipalRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DescribePrincipalRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..aOM<PrincipalRef>(2, _omitFieldNames ? '' : 'ref',
        subBuilder: PrincipalRef.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DescribePrincipalRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DescribePrincipalRequest copyWith(
          void Function(DescribePrincipalRequest) updates) =>
      super.copyWith((message) => updates(message as DescribePrincipalRequest))
          as DescribePrincipalRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DescribePrincipalRequest create() => DescribePrincipalRequest._();
  @$core.override
  DescribePrincipalRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DescribePrincipalRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DescribePrincipalRequest>(create);
  static DescribePrincipalRequest? _defaultInstance;

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);

  /// Principal to describe.
  @$pb.TagNumber(2)
  PrincipalRef get ref => $_getN(1);
  @$pb.TagNumber(2)
  set ref(PrincipalRef value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasRef() => $_has(1);
  @$pb.TagNumber(2)
  void clearRef() => $_clearField(2);
  @$pb.TagNumber(2)
  PrincipalRef ensureRef() => $_ensure(1);
}

/// DescribePrincipalResponse holds the principal and its roles.
class DescribePrincipalResponse extends $pb.GeneratedMessage {
  factory DescribePrincipalResponse({
    Principal? principal,
    $core.Iterable<Membership>? memberships,
    RbacError? error,
  }) {
    final result = create();
    if (principal != null) result.principal = principal;
    if (memberships != null) result.memberships.addAll(memberships);
    if (error != null) result.error = error;
    return result;
  }

  DescribePrincipalResponse._();

  factory DescribePrincipalResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DescribePrincipalResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DescribePrincipalResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<Principal>(1, _omitFieldNames ? '' : 'principal',
        subBuilder: Principal.create)
    ..pPM<Membership>(2, _omitFieldNames ? '' : 'memberships',
        subBuilder: Membership.create)
    ..aOM<RbacError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: RbacError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DescribePrincipalResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DescribePrincipalResponse copyWith(
          void Function(DescribePrincipalResponse) updates) =>
      super.copyWith((message) => updates(message as DescribePrincipalResponse))
          as DescribePrincipalResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DescribePrincipalResponse create() => DescribePrincipalResponse._();
  @$core.override
  DescribePrincipalResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DescribePrincipalResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DescribePrincipalResponse>(create);
  static DescribePrincipalResponse? _defaultInstance;

  /// The principal.
  @$pb.TagNumber(1)
  Principal get principal => $_getN(0);
  @$pb.TagNumber(1)
  set principal(Principal value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasPrincipal() => $_has(0);
  @$pb.TagNumber(1)
  void clearPrincipal() => $_clearField(1);
  @$pb.TagNumber(1)
  Principal ensurePrincipal() => $_ensure(0);

  /// Roles the principal is a direct member of.
  @$pb.TagNumber(2)
  $pb.PbList<Membership> get memberships => $_getList(1);

  /// Set when the call failed.
  @$pb.TagNumber(3)
  RbacError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(RbacError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  RbacError ensureError() => $_ensure(2);
}

enum ListGrantsRequest_Scope { principal, object, notSet }

/// ListGrantsRequest asks for grants by principal or by object.
class ListGrantsRequest extends $pb.GeneratedMessage {
  factory ListGrantsRequest({
    $core.String? sessionId,
    PrincipalRef? principal,
    GrantObject? object,
    $core.int? pageSize,
    $core.String? pageToken,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    if (principal != null) result.principal = principal;
    if (object != null) result.object = object;
    if (pageSize != null) result.pageSize = pageSize;
    if (pageToken != null) result.pageToken = pageToken;
    return result;
  }

  ListGrantsRequest._();

  factory ListGrantsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListGrantsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, ListGrantsRequest_Scope>
      _ListGrantsRequest_ScopeByTag = {
    2: ListGrantsRequest_Scope.principal,
    3: ListGrantsRequest_Scope.object,
    0: ListGrantsRequest_Scope.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListGrantsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [2, 3])
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..aOM<PrincipalRef>(2, _omitFieldNames ? '' : 'principal',
        subBuilder: PrincipalRef.create)
    ..aOM<GrantObject>(3, _omitFieldNames ? '' : 'object',
        subBuilder: GrantObject.create)
    ..aI(4, _omitFieldNames ? '' : 'pageSize', fieldType: $pb.PbFieldType.OU3)
    ..aOS(5, _omitFieldNames ? '' : 'pageToken')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGrantsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGrantsRequest copyWith(void Function(ListGrantsRequest) updates) =>
      super.copyWith((message) => updates(message as ListGrantsRequest))
          as ListGrantsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListGrantsRequest create() => ListGrantsRequest._();
  @$core.override
  ListGrantsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListGrantsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListGrantsRequest>(create);
  static ListGrantsRequest? _defaultInstance;

  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  ListGrantsRequest_Scope whichScope() =>
      _ListGrantsRequest_ScopeByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  void clearScope() => $_clearField($_whichOneof(0));

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);

  /// All grants a principal holds, direct and inherited.
  @$pb.TagNumber(2)
  PrincipalRef get principal => $_getN(1);
  @$pb.TagNumber(2)
  set principal(PrincipalRef value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasPrincipal() => $_has(1);
  @$pb.TagNumber(2)
  void clearPrincipal() => $_clearField(2);
  @$pb.TagNumber(2)
  PrincipalRef ensurePrincipal() => $_ensure(1);

  /// All grants on an object.
  @$pb.TagNumber(3)
  GrantObject get object => $_getN(2);
  @$pb.TagNumber(3)
  set object(GrantObject value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasObject() => $_has(2);
  @$pb.TagNumber(3)
  void clearObject() => $_clearField(3);
  @$pb.TagNumber(3)
  GrantObject ensureObject() => $_ensure(2);

  /// Page size; 0 means 500, larger values are capped at 500.
  @$pb.TagNumber(4)
  $core.int get pageSize => $_getIZ(3);
  @$pb.TagNumber(4)
  set pageSize($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPageSize() => $_has(3);
  @$pb.TagNumber(4)
  void clearPageSize() => $_clearField(4);

  /// next_page_token of the previous response; empty for the first page.
  @$pb.TagNumber(5)
  $core.String get pageToken => $_getSZ(4);
  @$pb.TagNumber(5)
  set pageToken($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasPageToken() => $_has(4);
  @$pb.TagNumber(5)
  void clearPageToken() => $_clearField(5);
}

/// ListGrantsResponse is one page of grants.
class ListGrantsResponse extends $pb.GeneratedMessage {
  factory ListGrantsResponse({
    $core.Iterable<Grant>? grants,
    $core.String? nextPageToken,
    RbacError? error,
  }) {
    final result = create();
    if (grants != null) result.grants.addAll(grants);
    if (nextPageToken != null) result.nextPageToken = nextPageToken;
    if (error != null) result.error = error;
    return result;
  }

  ListGrantsResponse._();

  factory ListGrantsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListGrantsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListGrantsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<Grant>(1, _omitFieldNames ? '' : 'grants', subBuilder: Grant.create)
    ..aOS(2, _omitFieldNames ? '' : 'nextPageToken')
    ..aOM<RbacError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: RbacError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGrantsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListGrantsResponse copyWith(void Function(ListGrantsResponse) updates) =>
      super.copyWith((message) => updates(message as ListGrantsResponse))
          as ListGrantsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListGrantsResponse create() => ListGrantsResponse._();
  @$core.override
  ListGrantsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListGrantsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListGrantsResponse>(create);
  static ListGrantsResponse? _defaultInstance;

  /// Grants in a stable order.
  @$pb.TagNumber(1)
  $pb.PbList<Grant> get grants => $_getList(0);

  /// Empty on the last page.
  @$pb.TagNumber(2)
  $core.String get nextPageToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set nextPageToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasNextPageToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearNextPageToken() => $_clearField(2);

  /// Set when the call failed.
  @$pb.TagNumber(3)
  RbacError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(RbacError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  RbacError ensureError() => $_ensure(2);
}

/// CreatePrincipal creates a user or role.
class CreatePrincipal extends $pb.GeneratedMessage {
  factory CreatePrincipal({
    PrincipalRef? ref,
    PrincipalKind? kind,
    $core.Iterable<PrincipalAttribute>? attributes,
    $core.String? password,
  }) {
    final result = create();
    if (ref != null) result.ref = ref;
    if (kind != null) result.kind = kind;
    if (attributes != null) result.attributes.addAll(attributes);
    if (password != null) result.password = password;
    return result;
  }

  CreatePrincipal._();

  factory CreatePrincipal.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory CreatePrincipal.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'CreatePrincipal',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<PrincipalRef>(1, _omitFieldNames ? '' : 'ref',
        subBuilder: PrincipalRef.create)
    ..aE<PrincipalKind>(2, _omitFieldNames ? '' : 'kind',
        enumValues: PrincipalKind.values)
    ..pPM<PrincipalAttribute>(3, _omitFieldNames ? '' : 'attributes',
        subBuilder: PrincipalAttribute.create)
    ..aOS(4, _omitFieldNames ? '' : 'password')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreatePrincipal clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  CreatePrincipal copyWith(void Function(CreatePrincipal) updates) =>
      super.copyWith((message) => updates(message as CreatePrincipal))
          as CreatePrincipal;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static CreatePrincipal create() => CreatePrincipal._();
  @$core.override
  CreatePrincipal createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static CreatePrincipal getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<CreatePrincipal>(create);
  static CreatePrincipal? _defaultInstance;

  /// Name to create.
  @$pb.TagNumber(1)
  PrincipalRef get ref => $_getN(0);
  @$pb.TagNumber(1)
  set ref(PrincipalRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRef() => $_has(0);
  @$pb.TagNumber(1)
  void clearRef() => $_clearField(1);
  @$pb.TagNumber(1)
  PrincipalRef ensureRef() => $_ensure(0);

  /// User or role.
  @$pb.TagNumber(2)
  PrincipalKind get kind => $_getN(1);
  @$pb.TagNumber(2)
  set kind(PrincipalKind value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasKind() => $_has(1);
  @$pb.TagNumber(2)
  void clearKind() => $_clearField(2);

  /// Initial attributes.
  @$pb.TagNumber(3)
  $pb.PbList<PrincipalAttribute> get attributes => $_getList(2);

  /// Initial password, if any. Excluded from history, logs, previews and
  /// audit.
  @$pb.TagNumber(4)
  $core.String get password => $_getSZ(3);
  @$pb.TagNumber(4)
  set password($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPassword() => $_has(3);
  @$pb.TagNumber(4)
  void clearPassword() => $_clearField(4);
}

/// AlterPrincipal changes attributes.
class AlterPrincipal extends $pb.GeneratedMessage {
  factory AlterPrincipal({
    PrincipalRef? ref,
    $core.Iterable<PrincipalAttribute>? attributes,
  }) {
    final result = create();
    if (ref != null) result.ref = ref;
    if (attributes != null) result.attributes.addAll(attributes);
    return result;
  }

  AlterPrincipal._();

  factory AlterPrincipal.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AlterPrincipal.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AlterPrincipal',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<PrincipalRef>(1, _omitFieldNames ? '' : 'ref',
        subBuilder: PrincipalRef.create)
    ..pPM<PrincipalAttribute>(2, _omitFieldNames ? '' : 'attributes',
        subBuilder: PrincipalAttribute.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AlterPrincipal clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AlterPrincipal copyWith(void Function(AlterPrincipal) updates) =>
      super.copyWith((message) => updates(message as AlterPrincipal))
          as AlterPrincipal;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AlterPrincipal create() => AlterPrincipal._();
  @$core.override
  AlterPrincipal createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AlterPrincipal getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AlterPrincipal>(create);
  static AlterPrincipal? _defaultInstance;

  /// Target.
  @$pb.TagNumber(1)
  PrincipalRef get ref => $_getN(0);
  @$pb.TagNumber(1)
  set ref(PrincipalRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRef() => $_has(0);
  @$pb.TagNumber(1)
  void clearRef() => $_clearField(1);
  @$pb.TagNumber(1)
  PrincipalRef ensureRef() => $_ensure(0);

  /// Attributes to set; others are untouched.
  @$pb.TagNumber(2)
  $pb.PbList<PrincipalAttribute> get attributes => $_getList(1);
}

/// DropPrincipal drops a user or role.
class DropPrincipal extends $pb.GeneratedMessage {
  factory DropPrincipal({
    PrincipalRef? ref,
  }) {
    final result = create();
    if (ref != null) result.ref = ref;
    return result;
  }

  DropPrincipal._();

  factory DropPrincipal.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DropPrincipal.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DropPrincipal',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<PrincipalRef>(1, _omitFieldNames ? '' : 'ref',
        subBuilder: PrincipalRef.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DropPrincipal clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DropPrincipal copyWith(void Function(DropPrincipal) updates) =>
      super.copyWith((message) => updates(message as DropPrincipal))
          as DropPrincipal;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DropPrincipal create() => DropPrincipal._();
  @$core.override
  DropPrincipal createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DropPrincipal getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DropPrincipal>(create);
  static DropPrincipal? _defaultInstance;

  /// Target.
  @$pb.TagNumber(1)
  PrincipalRef get ref => $_getN(0);
  @$pb.TagNumber(1)
  set ref(PrincipalRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRef() => $_has(0);
  @$pb.TagNumber(1)
  void clearRef() => $_clearField(1);
  @$pb.TagNumber(1)
  PrincipalRef ensureRef() => $_ensure(0);
}

/// GrantPrivileges grants privileges on an object.
class GrantPrivileges extends $pb.GeneratedMessage {
  factory GrantPrivileges({
    PrincipalRef? grantee,
    GrantObject? object,
    $core.Iterable<$core.String>? privileges,
    $core.bool? grantOption,
  }) {
    final result = create();
    if (grantee != null) result.grantee = grantee;
    if (object != null) result.object = object;
    if (privileges != null) result.privileges.addAll(privileges);
    if (grantOption != null) result.grantOption = grantOption;
    return result;
  }

  GrantPrivileges._();

  factory GrantPrivileges.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GrantPrivileges.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GrantPrivileges',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<PrincipalRef>(1, _omitFieldNames ? '' : 'grantee',
        subBuilder: PrincipalRef.create)
    ..aOM<GrantObject>(2, _omitFieldNames ? '' : 'object',
        subBuilder: GrantObject.create)
    ..pPS(3, _omitFieldNames ? '' : 'privileges')
    ..aOB(4, _omitFieldNames ? '' : 'grantOption')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GrantPrivileges clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GrantPrivileges copyWith(void Function(GrantPrivileges) updates) =>
      super.copyWith((message) => updates(message as GrantPrivileges))
          as GrantPrivileges;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GrantPrivileges create() => GrantPrivileges._();
  @$core.override
  GrantPrivileges createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GrantPrivileges getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GrantPrivileges>(create);
  static GrantPrivileges? _defaultInstance;

  /// Who receives them.
  @$pb.TagNumber(1)
  PrincipalRef get grantee => $_getN(0);
  @$pb.TagNumber(1)
  set grantee(PrincipalRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGrantee() => $_has(0);
  @$pb.TagNumber(1)
  void clearGrantee() => $_clearField(1);
  @$pb.TagNumber(1)
  PrincipalRef ensureGrantee() => $_ensure(0);

  /// What they apply to.
  @$pb.TagNumber(2)
  GrantObject get object => $_getN(1);
  @$pb.TagNumber(2)
  set object(GrantObject value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasObject() => $_has(1);
  @$pb.TagNumber(2)
  void clearObject() => $_clearField(2);
  @$pb.TagNumber(2)
  GrantObject ensureObject() => $_ensure(1);

  /// Privilege names.
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get privileges => $_getList(2);

  /// Grantee may pass them on.
  @$pb.TagNumber(4)
  $core.bool get grantOption => $_getBF(3);
  @$pb.TagNumber(4)
  set grantOption($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasGrantOption() => $_has(3);
  @$pb.TagNumber(4)
  void clearGrantOption() => $_clearField(4);
}

/// RevokePrivileges revokes privileges on an object.
class RevokePrivileges extends $pb.GeneratedMessage {
  factory RevokePrivileges({
    PrincipalRef? grantee,
    GrantObject? object,
    $core.Iterable<$core.String>? privileges,
  }) {
    final result = create();
    if (grantee != null) result.grantee = grantee;
    if (object != null) result.object = object;
    if (privileges != null) result.privileges.addAll(privileges);
    return result;
  }

  RevokePrivileges._();

  factory RevokePrivileges.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RevokePrivileges.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RevokePrivileges',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<PrincipalRef>(1, _omitFieldNames ? '' : 'grantee',
        subBuilder: PrincipalRef.create)
    ..aOM<GrantObject>(2, _omitFieldNames ? '' : 'object',
        subBuilder: GrantObject.create)
    ..pPS(3, _omitFieldNames ? '' : 'privileges')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RevokePrivileges clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RevokePrivileges copyWith(void Function(RevokePrivileges) updates) =>
      super.copyWith((message) => updates(message as RevokePrivileges))
          as RevokePrivileges;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RevokePrivileges create() => RevokePrivileges._();
  @$core.override
  RevokePrivileges createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RevokePrivileges getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RevokePrivileges>(create);
  static RevokePrivileges? _defaultInstance;

  /// Who loses them.
  @$pb.TagNumber(1)
  PrincipalRef get grantee => $_getN(0);
  @$pb.TagNumber(1)
  set grantee(PrincipalRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasGrantee() => $_has(0);
  @$pb.TagNumber(1)
  void clearGrantee() => $_clearField(1);
  @$pb.TagNumber(1)
  PrincipalRef ensureGrantee() => $_ensure(0);

  /// What they applied to.
  @$pb.TagNumber(2)
  GrantObject get object => $_getN(1);
  @$pb.TagNumber(2)
  set object(GrantObject value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasObject() => $_has(1);
  @$pb.TagNumber(2)
  void clearObject() => $_clearField(2);
  @$pb.TagNumber(2)
  GrantObject ensureObject() => $_ensure(1);

  /// Privilege names.
  @$pb.TagNumber(3)
  $pb.PbList<$core.String> get privileges => $_getList(2);
}

/// SetMembership adds or removes a role membership.
class SetMembership extends $pb.GeneratedMessage {
  factory SetMembership({
    PrincipalRef? member,
    PrincipalRef? role,
    $core.bool? granted,
    $core.bool? adminOption,
  }) {
    final result = create();
    if (member != null) result.member = member;
    if (role != null) result.role = role;
    if (granted != null) result.granted = granted;
    if (adminOption != null) result.adminOption = adminOption;
    return result;
  }

  SetMembership._();

  factory SetMembership.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SetMembership.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetMembership',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<PrincipalRef>(1, _omitFieldNames ? '' : 'member',
        subBuilder: PrincipalRef.create)
    ..aOM<PrincipalRef>(2, _omitFieldNames ? '' : 'role',
        subBuilder: PrincipalRef.create)
    ..aOB(3, _omitFieldNames ? '' : 'granted')
    ..aOB(4, _omitFieldNames ? '' : 'adminOption')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetMembership clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetMembership copyWith(void Function(SetMembership) updates) =>
      super.copyWith((message) => updates(message as SetMembership))
          as SetMembership;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SetMembership create() => SetMembership._();
  @$core.override
  SetMembership createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SetMembership getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetMembership>(create);
  static SetMembership? _defaultInstance;

  /// The member.
  @$pb.TagNumber(1)
  PrincipalRef get member => $_getN(0);
  @$pb.TagNumber(1)
  set member(PrincipalRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasMember() => $_has(0);
  @$pb.TagNumber(1)
  void clearMember() => $_clearField(1);
  @$pb.TagNumber(1)
  PrincipalRef ensureMember() => $_ensure(0);

  /// The role.
  @$pb.TagNumber(2)
  PrincipalRef get role => $_getN(1);
  @$pb.TagNumber(2)
  set role(PrincipalRef value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasRole() => $_has(1);
  @$pb.TagNumber(2)
  void clearRole() => $_clearField(2);
  @$pb.TagNumber(2)
  PrincipalRef ensureRole() => $_ensure(1);

  /// True grants the role, false revokes it.
  @$pb.TagNumber(3)
  $core.bool get granted => $_getBF(2);
  @$pb.TagNumber(3)
  set granted($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasGranted() => $_has(2);
  @$pb.TagNumber(3)
  void clearGranted() => $_clearField(3);

  /// With granted: member may grant the role on.
  @$pb.TagNumber(4)
  $core.bool get adminOption => $_getBF(3);
  @$pb.TagNumber(4)
  set adminOption($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasAdminOption() => $_has(3);
  @$pb.TagNumber(4)
  void clearAdminOption() => $_clearField(4);
}

/// SetPassword changes a password.
class SetPassword extends $pb.GeneratedMessage {
  factory SetPassword({
    PrincipalRef? ref,
    $core.String? password,
  }) {
    final result = create();
    if (ref != null) result.ref = ref;
    if (password != null) result.password = password;
    return result;
  }

  SetPassword._();

  factory SetPassword.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SetPassword.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SetPassword',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<PrincipalRef>(1, _omitFieldNames ? '' : 'ref',
        subBuilder: PrincipalRef.create)
    ..aOS(2, _omitFieldNames ? '' : 'password')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetPassword clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SetPassword copyWith(void Function(SetPassword) updates) =>
      super.copyWith((message) => updates(message as SetPassword))
          as SetPassword;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SetPassword create() => SetPassword._();
  @$core.override
  SetPassword createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SetPassword getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SetPassword>(create);
  static SetPassword? _defaultInstance;

  /// Target.
  @$pb.TagNumber(1)
  PrincipalRef get ref => $_getN(0);
  @$pb.TagNumber(1)
  set ref(PrincipalRef value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRef() => $_has(0);
  @$pb.TagNumber(1)
  void clearRef() => $_clearField(1);
  @$pb.TagNumber(1)
  PrincipalRef ensureRef() => $_ensure(0);

  /// New password. Excluded from history, logs, previews and audit.
  @$pb.TagNumber(2)
  $core.String get password => $_getSZ(1);
  @$pb.TagNumber(2)
  set password($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPassword() => $_has(1);
  @$pb.TagNumber(2)
  void clearPassword() => $_clearField(2);
}

enum RbacChange_Operation {
  createPrincipal,
  alterPrincipal,
  dropPrincipal,
  grant,
  revoke,
  setMembership,
  setPassword,
  notSet
}

/// RbacChange is one structured change. Core builds the statements.
class RbacChange extends $pb.GeneratedMessage {
  factory RbacChange({
    CreatePrincipal? createPrincipal,
    AlterPrincipal? alterPrincipal,
    DropPrincipal? dropPrincipal,
    GrantPrivileges? grant,
    RevokePrivileges? revoke,
    SetMembership? setMembership,
    SetPassword? setPassword,
  }) {
    final result = create();
    if (createPrincipal != null) result.createPrincipal = createPrincipal;
    if (alterPrincipal != null) result.alterPrincipal = alterPrincipal;
    if (dropPrincipal != null) result.dropPrincipal = dropPrincipal;
    if (grant != null) result.grant = grant;
    if (revoke != null) result.revoke = revoke;
    if (setMembership != null) result.setMembership = setMembership;
    if (setPassword != null) result.setPassword = setPassword;
    return result;
  }

  RbacChange._();

  factory RbacChange.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RbacChange.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, RbacChange_Operation>
      _RbacChange_OperationByTag = {
    1: RbacChange_Operation.createPrincipal,
    2: RbacChange_Operation.alterPrincipal,
    3: RbacChange_Operation.dropPrincipal,
    4: RbacChange_Operation.grant,
    5: RbacChange_Operation.revoke,
    6: RbacChange_Operation.setMembership,
    7: RbacChange_Operation.setPassword,
    0: RbacChange_Operation.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RbacChange',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2, 3, 4, 5, 6, 7])
    ..aOM<CreatePrincipal>(1, _omitFieldNames ? '' : 'createPrincipal',
        subBuilder: CreatePrincipal.create)
    ..aOM<AlterPrincipal>(2, _omitFieldNames ? '' : 'alterPrincipal',
        subBuilder: AlterPrincipal.create)
    ..aOM<DropPrincipal>(3, _omitFieldNames ? '' : 'dropPrincipal',
        subBuilder: DropPrincipal.create)
    ..aOM<GrantPrivileges>(4, _omitFieldNames ? '' : 'grant',
        subBuilder: GrantPrivileges.create)
    ..aOM<RevokePrivileges>(5, _omitFieldNames ? '' : 'revoke',
        subBuilder: RevokePrivileges.create)
    ..aOM<SetMembership>(6, _omitFieldNames ? '' : 'setMembership',
        subBuilder: SetMembership.create)
    ..aOM<SetPassword>(7, _omitFieldNames ? '' : 'setPassword',
        subBuilder: SetPassword.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RbacChange clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RbacChange copyWith(void Function(RbacChange) updates) =>
      super.copyWith((message) => updates(message as RbacChange)) as RbacChange;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RbacChange create() => RbacChange._();
  @$core.override
  RbacChange createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RbacChange getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RbacChange>(create);
  static RbacChange? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  @$pb.TagNumber(6)
  @$pb.TagNumber(7)
  RbacChange_Operation whichOperation() =>
      _RbacChange_OperationByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  @$pb.TagNumber(5)
  @$pb.TagNumber(6)
  @$pb.TagNumber(7)
  void clearOperation() => $_clearField($_whichOneof(0));

  /// Create a user or role.
  @$pb.TagNumber(1)
  CreatePrincipal get createPrincipal => $_getN(0);
  @$pb.TagNumber(1)
  set createPrincipal(CreatePrincipal value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasCreatePrincipal() => $_has(0);
  @$pb.TagNumber(1)
  void clearCreatePrincipal() => $_clearField(1);
  @$pb.TagNumber(1)
  CreatePrincipal ensureCreatePrincipal() => $_ensure(0);

  /// Alter attributes.
  @$pb.TagNumber(2)
  AlterPrincipal get alterPrincipal => $_getN(1);
  @$pb.TagNumber(2)
  set alterPrincipal(AlterPrincipal value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasAlterPrincipal() => $_has(1);
  @$pb.TagNumber(2)
  void clearAlterPrincipal() => $_clearField(2);
  @$pb.TagNumber(2)
  AlterPrincipal ensureAlterPrincipal() => $_ensure(1);

  /// Drop a user or role.
  @$pb.TagNumber(3)
  DropPrincipal get dropPrincipal => $_getN(2);
  @$pb.TagNumber(3)
  set dropPrincipal(DropPrincipal value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasDropPrincipal() => $_has(2);
  @$pb.TagNumber(3)
  void clearDropPrincipal() => $_clearField(3);
  @$pb.TagNumber(3)
  DropPrincipal ensureDropPrincipal() => $_ensure(2);

  /// Grant privileges.
  @$pb.TagNumber(4)
  GrantPrivileges get grant => $_getN(3);
  @$pb.TagNumber(4)
  set grant(GrantPrivileges value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasGrant() => $_has(3);
  @$pb.TagNumber(4)
  void clearGrant() => $_clearField(4);
  @$pb.TagNumber(4)
  GrantPrivileges ensureGrant() => $_ensure(3);

  /// Revoke privileges.
  @$pb.TagNumber(5)
  RevokePrivileges get revoke => $_getN(4);
  @$pb.TagNumber(5)
  set revoke(RevokePrivileges value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasRevoke() => $_has(4);
  @$pb.TagNumber(5)
  void clearRevoke() => $_clearField(5);
  @$pb.TagNumber(5)
  RevokePrivileges ensureRevoke() => $_ensure(4);

  /// Add or remove a membership.
  @$pb.TagNumber(6)
  SetMembership get setMembership => $_getN(5);
  @$pb.TagNumber(6)
  set setMembership(SetMembership value) => $_setField(6, value);
  @$pb.TagNumber(6)
  $core.bool hasSetMembership() => $_has(5);
  @$pb.TagNumber(6)
  void clearSetMembership() => $_clearField(6);
  @$pb.TagNumber(6)
  SetMembership ensureSetMembership() => $_ensure(5);

  /// Change a password.
  @$pb.TagNumber(7)
  SetPassword get setPassword => $_getN(6);
  @$pb.TagNumber(7)
  set setPassword(SetPassword value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasSetPassword() => $_has(6);
  @$pb.TagNumber(7)
  void clearSetPassword() => $_clearField(7);
  @$pb.TagNumber(7)
  SetPassword ensureSetPassword() => $_ensure(6);
}

/// RbacWarning is something the user must see before applying.
class RbacWarning extends $pb.GeneratedMessage {
  factory RbacWarning({
    RbacWarningKind? kind,
    $core.String? message,
  }) {
    final result = create();
    if (kind != null) result.kind = kind;
    if (message != null) result.message = message;
    return result;
  }

  RbacWarning._();

  factory RbacWarning.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory RbacWarning.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'RbacWarning',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<RbacWarningKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: RbacWarningKind.values)
    ..aOS(2, _omitFieldNames ? '' : 'message')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RbacWarning clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  RbacWarning copyWith(void Function(RbacWarning) updates) =>
      super.copyWith((message) => updates(message as RbacWarning))
          as RbacWarning;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static RbacWarning create() => RbacWarning._();
  @$core.override
  RbacWarning createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static RbacWarning getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<RbacWarning>(create);
  static RbacWarning? _defaultInstance;

  /// Class.
  @$pb.TagNumber(1)
  RbacWarningKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(RbacWarningKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  /// Human-readable detail.
  @$pb.TagNumber(2)
  $core.String get message => $_getSZ(1);
  @$pb.TagNumber(2)
  set message($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessage() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessage() => $_clearField(2);
}

/// PreviewChangeRequest carries the change to preview.
class PreviewChangeRequest extends $pb.GeneratedMessage {
  factory PreviewChangeRequest({
    $core.String? sessionId,
    RbacChange? change,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    if (change != null) result.change = change;
    return result;
  }

  PreviewChangeRequest._();

  factory PreviewChangeRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PreviewChangeRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PreviewChangeRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..aOM<RbacChange>(2, _omitFieldNames ? '' : 'change',
        subBuilder: RbacChange.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreviewChangeRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreviewChangeRequest copyWith(void Function(PreviewChangeRequest) updates) =>
      super.copyWith((message) => updates(message as PreviewChangeRequest))
          as PreviewChangeRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PreviewChangeRequest create() => PreviewChangeRequest._();
  @$core.override
  PreviewChangeRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PreviewChangeRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PreviewChangeRequest>(create);
  static PreviewChangeRequest? _defaultInstance;

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);

  /// The change.
  @$pb.TagNumber(2)
  RbacChange get change => $_getN(1);
  @$pb.TagNumber(2)
  set change(RbacChange value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasChange() => $_has(1);
  @$pb.TagNumber(2)
  void clearChange() => $_clearField(2);
  @$pb.TagNumber(2)
  RbacChange ensureChange() => $_ensure(1);
}

/// PreviewChangeResponse is the preview.
class PreviewChangeResponse extends $pb.GeneratedMessage {
  factory PreviewChangeResponse({
    $core.String? previewToken,
    $core.String? script,
    $core.Iterable<RbacWarning>? warnings,
    RbacError? error,
  }) {
    final result = create();
    if (previewToken != null) result.previewToken = previewToken;
    if (script != null) result.script = script;
    if (warnings != null) result.warnings.addAll(warnings);
    if (error != null) result.error = error;
    return result;
  }

  PreviewChangeResponse._();

  factory PreviewChangeResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PreviewChangeResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PreviewChangeResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'previewToken')
    ..aOS(2, _omitFieldNames ? '' : 'script')
    ..pPM<RbacWarning>(3, _omitFieldNames ? '' : 'warnings',
        subBuilder: RbacWarning.create)
    ..aOM<RbacError>(4, _omitFieldNames ? '' : 'error',
        subBuilder: RbacError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreviewChangeResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreviewChangeResponse copyWith(
          void Function(PreviewChangeResponse) updates) =>
      super.copyWith((message) => updates(message as PreviewChangeResponse))
          as PreviewChangeResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PreviewChangeResponse create() => PreviewChangeResponse._();
  @$core.override
  PreviewChangeResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PreviewChangeResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PreviewChangeResponse>(create);
  static PreviewChangeResponse? _defaultInstance;

  /// Token to pass to ApplyChange with the same change.
  @$pb.TagNumber(1)
  $core.String get previewToken => $_getSZ(0);
  @$pb.TagNumber(1)
  set previewToken($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasPreviewToken() => $_has(0);
  @$pb.TagNumber(1)
  void clearPreviewToken() => $_clearField(1);

  /// Statements or commands, with passwords shown as ********.
  @$pb.TagNumber(2)
  $core.String get script => $_getSZ(1);
  @$pb.TagNumber(2)
  set script($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasScript() => $_has(1);
  @$pb.TagNumber(2)
  void clearScript() => $_clearField(2);

  /// Warnings to show before applying.
  @$pb.TagNumber(3)
  $pb.PbList<RbacWarning> get warnings => $_getList(2);

  /// Set when the change cannot be previewed.
  @$pb.TagNumber(4)
  RbacError get error => $_getN(3);
  @$pb.TagNumber(4)
  set error(RbacError value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasError() => $_has(3);
  @$pb.TagNumber(4)
  void clearError() => $_clearField(4);
  @$pb.TagNumber(4)
  RbacError ensureError() => $_ensure(3);
}

/// ApplyChangeRequest applies a previewed change.
class ApplyChangeRequest extends $pb.GeneratedMessage {
  factory ApplyChangeRequest({
    $core.String? sessionId,
    $core.String? previewToken,
    RbacChange? change,
    $core.bool? confirmed,
    $core.bool? confirmedSelfLockout,
  }) {
    final result = create();
    if (sessionId != null) result.sessionId = sessionId;
    if (previewToken != null) result.previewToken = previewToken;
    if (change != null) result.change = change;
    if (confirmed != null) result.confirmed = confirmed;
    if (confirmedSelfLockout != null)
      result.confirmedSelfLockout = confirmedSelfLockout;
    return result;
  }

  ApplyChangeRequest._();

  factory ApplyChangeRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ApplyChangeRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ApplyChangeRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sessionId')
    ..aOS(2, _omitFieldNames ? '' : 'previewToken')
    ..aOM<RbacChange>(3, _omitFieldNames ? '' : 'change',
        subBuilder: RbacChange.create)
    ..aOB(4, _omitFieldNames ? '' : 'confirmed')
    ..aOB(5, _omitFieldNames ? '' : 'confirmedSelfLockout')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplyChangeRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplyChangeRequest copyWith(void Function(ApplyChangeRequest) updates) =>
      super.copyWith((message) => updates(message as ApplyChangeRequest))
          as ApplyChangeRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ApplyChangeRequest create() => ApplyChangeRequest._();
  @$core.override
  ApplyChangeRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ApplyChangeRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ApplyChangeRequest>(create);
  static ApplyChangeRequest? _defaultInstance;

  /// Session id from SessionService.
  @$pb.TagNumber(1)
  $core.String get sessionId => $_getSZ(0);
  @$pb.TagNumber(1)
  set sessionId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSessionId() => $_has(0);
  @$pb.TagNumber(1)
  void clearSessionId() => $_clearField(1);

  /// Token from PreviewChange.
  @$pb.TagNumber(2)
  $core.String get previewToken => $_getSZ(1);
  @$pb.TagNumber(2)
  set previewToken($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasPreviewToken() => $_has(1);
  @$pb.TagNumber(2)
  void clearPreviewToken() => $_clearField(2);

  /// The same change that was previewed.
  @$pb.TagNumber(3)
  RbacChange get change => $_getN(2);
  @$pb.TagNumber(3)
  set change(RbacChange value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasChange() => $_has(2);
  @$pb.TagNumber(3)
  void clearChange() => $_clearField(3);
  @$pb.TagNumber(3)
  RbacChange ensureChange() => $_ensure(2);

  /// The user confirmed a production change.
  @$pb.TagNumber(4)
  $core.bool get confirmed => $_getBF(3);
  @$pb.TagNumber(4)
  set confirmed($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasConfirmed() => $_has(3);
  @$pb.TagNumber(4)
  void clearConfirmed() => $_clearField(4);

  /// The user confirmed a possible self-lockout.
  @$pb.TagNumber(5)
  $core.bool get confirmedSelfLockout => $_getBF(4);
  @$pb.TagNumber(5)
  set confirmedSelfLockout($core.bool value) => $_setBool(4, value);
  @$pb.TagNumber(5)
  $core.bool hasConfirmedSelfLockout() => $_has(4);
  @$pb.TagNumber(5)
  void clearConfirmedSelfLockout() => $_clearField(5);
}

/// ApplyChangeResponse reports the outcome.
class ApplyChangeResponse extends $pb.GeneratedMessage {
  factory ApplyChangeResponse({
    $core.String? script,
    RbacError? error,
  }) {
    final result = create();
    if (script != null) result.script = script;
    if (error != null) result.error = error;
    return result;
  }

  ApplyChangeResponse._();

  factory ApplyChangeResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ApplyChangeResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ApplyChangeResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'script')
    ..aOM<RbacError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: RbacError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplyChangeResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ApplyChangeResponse copyWith(void Function(ApplyChangeResponse) updates) =>
      super.copyWith((message) => updates(message as ApplyChangeResponse))
          as ApplyChangeResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ApplyChangeResponse create() => ApplyChangeResponse._();
  @$core.override
  ApplyChangeResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ApplyChangeResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ApplyChangeResponse>(create);
  static ApplyChangeResponse? _defaultInstance;

  /// The redacted script that ran; also what history records.
  @$pb.TagNumber(1)
  $core.String get script => $_getSZ(0);
  @$pb.TagNumber(1)
  set script($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasScript() => $_has(0);
  @$pb.TagNumber(1)
  void clearScript() => $_clearField(1);

  /// Set when nothing was applied.
  @$pb.TagNumber(2)
  RbacError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(RbacError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  RbacError ensureError() => $_ensure(1);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
