// This is a generated file - do not edit.
//
// Generated from queravue/v1/assistant.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:core' as $core;

import 'package:protobuf/protobuf.dart' as $pb;

import 'assistant.pbenum.dart';
import 'explain.pb.dart' as $1;

export 'package:protobuf/protobuf.dart' show GeneratedMessageGenericExtensions;

export 'assistant.pbenum.dart';

/// AssistantError is a typed failure.
class AssistantError extends $pb.GeneratedMessage {
  factory AssistantError({
    AssistantErrorKind? kind,
    $core.String? message,
    $core.String? hint,
  }) {
    final result = create();
    if (kind != null) result.kind = kind;
    if (message != null) result.message = message;
    if (hint != null) result.hint = hint;
    return result;
  }

  AssistantError._();

  factory AssistantError.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AssistantError.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AssistantError',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aE<AssistantErrorKind>(1, _omitFieldNames ? '' : 'kind',
        enumValues: AssistantErrorKind.values)
    ..aOS(2, _omitFieldNames ? '' : 'message')
    ..aOS(3, _omitFieldNames ? '' : 'hint')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AssistantError clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AssistantError copyWith(void Function(AssistantError) updates) =>
      super.copyWith((message) => updates(message as AssistantError))
          as AssistantError;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AssistantError create() => AssistantError._();
  @$core.override
  AssistantError createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AssistantError getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AssistantError>(create);
  static AssistantError? _defaultInstance;

  /// Failure class.
  @$pb.TagNumber(1)
  AssistantErrorKind get kind => $_getN(0);
  @$pb.TagNumber(1)
  set kind(AssistantErrorKind value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasKind() => $_has(0);
  @$pb.TagNumber(1)
  void clearKind() => $_clearField(1);

  /// Human-readable detail. Never holds the key or row values.
  @$pb.TagNumber(2)
  $core.String get message => $_getSZ(1);
  @$pb.TagNumber(2)
  set message($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasMessage() => $_has(1);
  @$pb.TagNumber(2)
  void clearMessage() => $_clearField(2);

  /// What the user can do about it, if core knows.
  @$pb.TagNumber(3)
  $core.String get hint => $_getSZ(2);
  @$pb.TagNumber(3)
  set hint($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasHint() => $_has(2);
  @$pb.TagNumber(3)
  void clearHint() => $_clearField(3);
}

/// AssistantProvider is one configured provider. The key is never part of it.
class AssistantProvider extends $pb.GeneratedMessage {
  factory AssistantProvider({
    $core.String? id,
    $core.String? name,
    AssistantProviderKind? kind,
    $core.String? baseUrl,
    $core.String? model,
    $core.String? effort,
    $core.double? temperature,
    $core.bool? hasApiKey,
    $core.bool? local,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (name != null) result.name = name;
    if (kind != null) result.kind = kind;
    if (baseUrl != null) result.baseUrl = baseUrl;
    if (model != null) result.model = model;
    if (effort != null) result.effort = effort;
    if (temperature != null) result.temperature = temperature;
    if (hasApiKey != null) result.hasApiKey = hasApiKey;
    if (local != null) result.local = local;
    return result;
  }

  AssistantProvider._();

  factory AssistantProvider.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AssistantProvider.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AssistantProvider',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'name')
    ..aE<AssistantProviderKind>(3, _omitFieldNames ? '' : 'kind',
        enumValues: AssistantProviderKind.values)
    ..aOS(4, _omitFieldNames ? '' : 'baseUrl')
    ..aOS(5, _omitFieldNames ? '' : 'model')
    ..aOS(6, _omitFieldNames ? '' : 'effort')
    ..aD(7, _omitFieldNames ? '' : 'temperature')
    ..aOB(8, _omitFieldNames ? '' : 'hasApiKey')
    ..aOB(9, _omitFieldNames ? '' : 'local')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AssistantProvider clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AssistantProvider copyWith(void Function(AssistantProvider) updates) =>
      super.copyWith((message) => updates(message as AssistantProvider))
          as AssistantProvider;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AssistantProvider create() => AssistantProvider._();
  @$core.override
  AssistantProvider createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AssistantProvider getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AssistantProvider>(create);
  static AssistantProvider? _defaultInstance;

  /// Core-assigned id. Empty on create.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// Display name.
  @$pb.TagNumber(2)
  $core.String get name => $_getSZ(1);
  @$pb.TagNumber(2)
  set name($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasName() => $_has(1);
  @$pb.TagNumber(2)
  void clearName() => $_clearField(2);

  /// Provider API.
  @$pb.TagNumber(3)
  AssistantProviderKind get kind => $_getN(2);
  @$pb.TagNumber(3)
  set kind(AssistantProviderKind value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasKind() => $_has(2);
  @$pb.TagNumber(3)
  void clearKind() => $_clearField(3);

  /// API base URL. Empty means the kind's default.
  @$pb.TagNumber(4)
  $core.String get baseUrl => $_getSZ(3);
  @$pb.TagNumber(4)
  set baseUrl($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasBaseUrl() => $_has(3);
  @$pb.TagNumber(4)
  void clearBaseUrl() => $_clearField(4);

  /// Model id used for requests, from ListModels.
  @$pb.TagNumber(5)
  $core.String get model => $_getSZ(4);
  @$pb.TagNumber(5)
  set model($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasModel() => $_has(4);
  @$pb.TagNumber(5)
  void clearModel() => $_clearField(5);

  /// Effort level for APIs that take one (e.g. "low", "medium", "high").
  /// Empty means the provider default.
  @$pb.TagNumber(6)
  $core.String get effort => $_getSZ(5);
  @$pb.TagNumber(6)
  set effort($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasEffort() => $_has(5);
  @$pb.TagNumber(6)
  void clearEffort() => $_clearField(6);

  /// Sampling temperature for APIs that take one. Unset means the default.
  @$pb.TagNumber(7)
  $core.double get temperature => $_getN(6);
  @$pb.TagNumber(7)
  set temperature($core.double value) => $_setDouble(6, value);
  @$pb.TagNumber(7)
  $core.bool hasTemperature() => $_has(6);
  @$pb.TagNumber(7)
  void clearTemperature() => $_clearField(7);

  /// Output only: whether a key is stored in the keychain.
  @$pb.TagNumber(8)
  $core.bool get hasApiKey => $_getBF(7);
  @$pb.TagNumber(8)
  set hasApiKey($core.bool value) => $_setBool(7, value);
  @$pb.TagNumber(8)
  $core.bool hasHasApiKey() => $_has(7);
  @$pb.TagNumber(8)
  void clearHasApiKey() => $_clearField(8);

  /// Output only: the base URL is on loopback, so nothing leaves the machine.
  @$pb.TagNumber(9)
  $core.bool get local => $_getBF(8);
  @$pb.TagNumber(9)
  set local($core.bool value) => $_setBool(8, value);
  @$pb.TagNumber(9)
  $core.bool hasLocal() => $_has(8);
  @$pb.TagNumber(9)
  void clearLocal() => $_clearField(9);
}

/// ListProvidersRequest has no fields.
class ListProvidersRequest extends $pb.GeneratedMessage {
  factory ListProvidersRequest() => create();

  ListProvidersRequest._();

  factory ListProvidersRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListProvidersRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListProvidersRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListProvidersRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListProvidersRequest copyWith(void Function(ListProvidersRequest) updates) =>
      super.copyWith((message) => updates(message as ListProvidersRequest))
          as ListProvidersRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListProvidersRequest create() => ListProvidersRequest._();
  @$core.override
  ListProvidersRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListProvidersRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListProvidersRequest>(create);
  static ListProvidersRequest? _defaultInstance;
}

/// ListProvidersResponse returns every configured provider.
class ListProvidersResponse extends $pb.GeneratedMessage {
  factory ListProvidersResponse({
    $core.Iterable<AssistantProvider>? providers,
  }) {
    final result = create();
    if (providers != null) result.providers.addAll(providers);
    return result;
  }

  ListProvidersResponse._();

  factory ListProvidersResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListProvidersResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListProvidersResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<AssistantProvider>(1, _omitFieldNames ? '' : 'providers',
        subBuilder: AssistantProvider.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListProvidersResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListProvidersResponse copyWith(
          void Function(ListProvidersResponse) updates) =>
      super.copyWith((message) => updates(message as ListProvidersResponse))
          as ListProvidersResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListProvidersResponse create() => ListProvidersResponse._();
  @$core.override
  ListProvidersResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListProvidersResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListProvidersResponse>(create);
  static ListProvidersResponse? _defaultInstance;

  /// Configured providers.
  @$pb.TagNumber(1)
  $pb.PbList<AssistantProvider> get providers => $_getList(0);
}

/// SaveProviderRequest creates (empty id) or updates a provider.
class SaveProviderRequest extends $pb.GeneratedMessage {
  factory SaveProviderRequest({
    AssistantProvider? provider,
    $core.String? apiKey,
    $core.bool? clearApiKey_3,
  }) {
    final result = create();
    if (provider != null) result.provider = provider;
    if (apiKey != null) result.apiKey = apiKey;
    if (clearApiKey_3 != null) result.clearApiKey_3 = clearApiKey_3;
    return result;
  }

  SaveProviderRequest._();

  factory SaveProviderRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SaveProviderRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SaveProviderRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<AssistantProvider>(1, _omitFieldNames ? '' : 'provider',
        subBuilder: AssistantProvider.create)
    ..aOS(2, _omitFieldNames ? '' : 'apiKey')
    ..aOB(3, _omitFieldNames ? '' : 'clearApiKey')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveProviderRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveProviderRequest copyWith(void Function(SaveProviderRequest) updates) =>
      super.copyWith((message) => updates(message as SaveProviderRequest))
          as SaveProviderRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SaveProviderRequest create() => SaveProviderRequest._();
  @$core.override
  SaveProviderRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SaveProviderRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SaveProviderRequest>(create);
  static SaveProviderRequest? _defaultInstance;

  /// Provider to save.
  @$pb.TagNumber(1)
  AssistantProvider get provider => $_getN(0);
  @$pb.TagNumber(1)
  set provider(AssistantProvider value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasProvider() => $_has(0);
  @$pb.TagNumber(1)
  void clearProvider() => $_clearField(1);
  @$pb.TagNumber(1)
  AssistantProvider ensureProvider() => $_ensure(0);

  /// New API key. Unset keeps the stored one.
  @$pb.TagNumber(2)
  $core.String get apiKey => $_getSZ(1);
  @$pb.TagNumber(2)
  set apiKey($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasApiKey() => $_has(1);
  @$pb.TagNumber(2)
  void clearApiKey() => $_clearField(2);

  /// Remove the stored key. Ignored when api_key is set.
  @$pb.TagNumber(3)
  $core.bool get clearApiKey_3 => $_getBF(2);
  @$pb.TagNumber(3)
  set clearApiKey_3($core.bool value) => $_setBool(2, value);
  @$pb.TagNumber(3)
  $core.bool hasClearApiKey_3() => $_has(2);
  @$pb.TagNumber(3)
  void clearClearApiKey_3() => $_clearField(3);
}

/// SaveProviderResponse returns the saved provider or an error.
class SaveProviderResponse extends $pb.GeneratedMessage {
  factory SaveProviderResponse({
    AssistantProvider? provider,
    AssistantError? error,
  }) {
    final result = create();
    if (provider != null) result.provider = provider;
    if (error != null) result.error = error;
    return result;
  }

  SaveProviderResponse._();

  factory SaveProviderResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory SaveProviderResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'SaveProviderResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<AssistantProvider>(1, _omitFieldNames ? '' : 'provider',
        subBuilder: AssistantProvider.create)
    ..aOM<AssistantError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: AssistantError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveProviderResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  SaveProviderResponse copyWith(void Function(SaveProviderResponse) updates) =>
      super.copyWith((message) => updates(message as SaveProviderResponse))
          as SaveProviderResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static SaveProviderResponse create() => SaveProviderResponse._();
  @$core.override
  SaveProviderResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static SaveProviderResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<SaveProviderResponse>(create);
  static SaveProviderResponse? _defaultInstance;

  /// Saved provider with output fields filled.
  @$pb.TagNumber(1)
  AssistantProvider get provider => $_getN(0);
  @$pb.TagNumber(1)
  set provider(AssistantProvider value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasProvider() => $_has(0);
  @$pb.TagNumber(1)
  void clearProvider() => $_clearField(1);
  @$pb.TagNumber(1)
  AssistantProvider ensureProvider() => $_ensure(0);

  /// Set when nothing was saved.
  @$pb.TagNumber(2)
  AssistantError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(AssistantError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  AssistantError ensureError() => $_ensure(1);
}

/// DeleteProviderRequest names the provider to remove.
class DeleteProviderRequest extends $pb.GeneratedMessage {
  factory DeleteProviderRequest({
    $core.String? id,
  }) {
    final result = create();
    if (id != null) result.id = id;
    return result;
  }

  DeleteProviderRequest._();

  factory DeleteProviderRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DeleteProviderRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteProviderRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteProviderRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteProviderRequest copyWith(
          void Function(DeleteProviderRequest) updates) =>
      super.copyWith((message) => updates(message as DeleteProviderRequest))
          as DeleteProviderRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DeleteProviderRequest create() => DeleteProviderRequest._();
  @$core.override
  DeleteProviderRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DeleteProviderRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteProviderRequest>(create);
  static DeleteProviderRequest? _defaultInstance;

  /// Provider id.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);
}

/// DeleteProviderResponse is empty on success.
class DeleteProviderResponse extends $pb.GeneratedMessage {
  factory DeleteProviderResponse({
    AssistantError? error,
  }) {
    final result = create();
    if (error != null) result.error = error;
    return result;
  }

  DeleteProviderResponse._();

  factory DeleteProviderResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory DeleteProviderResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'DeleteProviderResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<AssistantError>(1, _omitFieldNames ? '' : 'error',
        subBuilder: AssistantError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteProviderResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  DeleteProviderResponse copyWith(
          void Function(DeleteProviderResponse) updates) =>
      super.copyWith((message) => updates(message as DeleteProviderResponse))
          as DeleteProviderResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static DeleteProviderResponse create() => DeleteProviderResponse._();
  @$core.override
  DeleteProviderResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static DeleteProviderResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<DeleteProviderResponse>(create);
  static DeleteProviderResponse? _defaultInstance;

  /// Set when nothing was deleted.
  @$pb.TagNumber(1)
  AssistantError get error => $_getN(0);
  @$pb.TagNumber(1)
  set error(AssistantError value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasError() => $_has(0);
  @$pb.TagNumber(1)
  void clearError() => $_clearField(1);
  @$pb.TagNumber(1)
  AssistantError ensureError() => $_ensure(0);
}

/// TestProviderRequest names the provider to test.
class TestProviderRequest extends $pb.GeneratedMessage {
  factory TestProviderRequest({
    $core.String? id,
  }) {
    final result = create();
    if (id != null) result.id = id;
    return result;
  }

  TestProviderRequest._();

  factory TestProviderRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TestProviderRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TestProviderRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TestProviderRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TestProviderRequest copyWith(void Function(TestProviderRequest) updates) =>
      super.copyWith((message) => updates(message as TestProviderRequest))
          as TestProviderRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TestProviderRequest create() => TestProviderRequest._();
  @$core.override
  TestProviderRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TestProviderRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TestProviderRequest>(create);
  static TestProviderRequest? _defaultInstance;

  /// Provider id.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);
}

/// TestProviderResponse reports the test outcome.
class TestProviderResponse extends $pb.GeneratedMessage {
  factory TestProviderResponse({
    $core.bool? ok,
    $core.int? latencyMs,
    AssistantError? error,
  }) {
    final result = create();
    if (ok != null) result.ok = ok;
    if (latencyMs != null) result.latencyMs = latencyMs;
    if (error != null) result.error = error;
    return result;
  }

  TestProviderResponse._();

  factory TestProviderResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory TestProviderResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'TestProviderResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOB(1, _omitFieldNames ? '' : 'ok')
    ..aI(2, _omitFieldNames ? '' : 'latencyMs', fieldType: $pb.PbFieldType.OU3)
    ..aOM<AssistantError>(3, _omitFieldNames ? '' : 'error',
        subBuilder: AssistantError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TestProviderResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  TestProviderResponse copyWith(void Function(TestProviderResponse) updates) =>
      super.copyWith((message) => updates(message as TestProviderResponse))
          as TestProviderResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static TestProviderResponse create() => TestProviderResponse._();
  @$core.override
  TestProviderResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static TestProviderResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<TestProviderResponse>(create);
  static TestProviderResponse? _defaultInstance;

  /// Whether the provider answered.
  @$pb.TagNumber(1)
  $core.bool get ok => $_getBF(0);
  @$pb.TagNumber(1)
  set ok($core.bool value) => $_setBool(0, value);
  @$pb.TagNumber(1)
  $core.bool hasOk() => $_has(0);
  @$pb.TagNumber(1)
  void clearOk() => $_clearField(1);

  /// Round-trip time in milliseconds.
  @$pb.TagNumber(2)
  $core.int get latencyMs => $_getIZ(1);
  @$pb.TagNumber(2)
  set latencyMs($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasLatencyMs() => $_has(1);
  @$pb.TagNumber(2)
  void clearLatencyMs() => $_clearField(2);

  /// Set when ok is false.
  @$pb.TagNumber(3)
  AssistantError get error => $_getN(2);
  @$pb.TagNumber(3)
  set error(AssistantError value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasError() => $_has(2);
  @$pb.TagNumber(3)
  void clearError() => $_clearField(3);
  @$pb.TagNumber(3)
  AssistantError ensureError() => $_ensure(2);
}

/// ListModelsRequest names the provider to ask.
class ListModelsRequest extends $pb.GeneratedMessage {
  factory ListModelsRequest({
    $core.String? providerId,
  }) {
    final result = create();
    if (providerId != null) result.providerId = providerId;
    return result;
  }

  ListModelsRequest._();

  factory ListModelsRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListModelsRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListModelsRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'providerId')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListModelsRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListModelsRequest copyWith(void Function(ListModelsRequest) updates) =>
      super.copyWith((message) => updates(message as ListModelsRequest))
          as ListModelsRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListModelsRequest create() => ListModelsRequest._();
  @$core.override
  ListModelsRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListModelsRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListModelsRequest>(create);
  static ListModelsRequest? _defaultInstance;

  /// Provider id.
  @$pb.TagNumber(1)
  $core.String get providerId => $_getSZ(0);
  @$pb.TagNumber(1)
  set providerId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasProviderId() => $_has(0);
  @$pb.TagNumber(1)
  void clearProviderId() => $_clearField(1);
}

/// AssistantModel is one model a provider offers.
class AssistantModel extends $pb.GeneratedMessage {
  factory AssistantModel({
    $core.String? id,
    $core.String? displayName,
  }) {
    final result = create();
    if (id != null) result.id = id;
    if (displayName != null) result.displayName = displayName;
    return result;
  }

  AssistantModel._();

  factory AssistantModel.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AssistantModel.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AssistantModel',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'id')
    ..aOS(2, _omitFieldNames ? '' : 'displayName')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AssistantModel clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AssistantModel copyWith(void Function(AssistantModel) updates) =>
      super.copyWith((message) => updates(message as AssistantModel))
          as AssistantModel;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AssistantModel create() => AssistantModel._();
  @$core.override
  AssistantModel createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AssistantModel getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AssistantModel>(create);
  static AssistantModel? _defaultInstance;

  /// Model id sent in requests.
  @$pb.TagNumber(1)
  $core.String get id => $_getSZ(0);
  @$pb.TagNumber(1)
  set id($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasId() => $_has(0);
  @$pb.TagNumber(1)
  void clearId() => $_clearField(1);

  /// Display name, if the provider reports one.
  @$pb.TagNumber(2)
  $core.String get displayName => $_getSZ(1);
  @$pb.TagNumber(2)
  set displayName($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasDisplayName() => $_has(1);
  @$pb.TagNumber(2)
  void clearDisplayName() => $_clearField(2);
}

/// ListModelsResponse returns the provider's models.
class ListModelsResponse extends $pb.GeneratedMessage {
  factory ListModelsResponse({
    $core.Iterable<AssistantModel>? models,
    AssistantError? error,
  }) {
    final result = create();
    if (models != null) result.models.addAll(models);
    if (error != null) result.error = error;
    return result;
  }

  ListModelsResponse._();

  factory ListModelsResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ListModelsResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ListModelsResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<AssistantModel>(1, _omitFieldNames ? '' : 'models',
        subBuilder: AssistantModel.create)
    ..aOM<AssistantError>(2, _omitFieldNames ? '' : 'error',
        subBuilder: AssistantError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListModelsResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ListModelsResponse copyWith(void Function(ListModelsResponse) updates) =>
      super.copyWith((message) => updates(message as ListModelsResponse))
          as ListModelsResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ListModelsResponse create() => ListModelsResponse._();
  @$core.override
  ListModelsResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ListModelsResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ListModelsResponse>(create);
  static ListModelsResponse? _defaultInstance;

  /// Models, in the provider's order.
  @$pb.TagNumber(1)
  $pb.PbList<AssistantModel> get models => $_getList(0);

  /// Set when the list could not be fetched.
  @$pb.TagNumber(2)
  AssistantError get error => $_getN(1);
  @$pb.TagNumber(2)
  set error(AssistantError value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasError() => $_has(1);
  @$pb.TagNumber(2)
  void clearError() => $_clearField(2);
  @$pb.TagNumber(2)
  AssistantError ensureError() => $_ensure(1);
}

/// AssistantRequest is the input of PreviewContext and Generate. Schema context
/// is read from the session's cached catalogs; no query runs on the database.
class AssistantRequest extends $pb.GeneratedMessage {
  factory AssistantRequest({
    $core.String? providerId,
    AssistantTask? task,
    $core.String? sessionId,
    $core.String? prompt,
    $core.String? queryText,
    $core.String? errorText,
    $1.Plan? plan,
  }) {
    final result = create();
    if (providerId != null) result.providerId = providerId;
    if (task != null) result.task = task;
    if (sessionId != null) result.sessionId = sessionId;
    if (prompt != null) result.prompt = prompt;
    if (queryText != null) result.queryText = queryText;
    if (errorText != null) result.errorText = errorText;
    if (plan != null) result.plan = plan;
    return result;
  }

  AssistantRequest._();

  factory AssistantRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AssistantRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AssistantRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'providerId')
    ..aE<AssistantTask>(2, _omitFieldNames ? '' : 'task',
        enumValues: AssistantTask.values)
    ..aOS(3, _omitFieldNames ? '' : 'sessionId')
    ..aOS(4, _omitFieldNames ? '' : 'prompt')
    ..aOS(5, _omitFieldNames ? '' : 'queryText')
    ..aOS(6, _omitFieldNames ? '' : 'errorText')
    ..aOM<$1.Plan>(7, _omitFieldNames ? '' : 'plan', subBuilder: $1.Plan.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AssistantRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AssistantRequest copyWith(void Function(AssistantRequest) updates) =>
      super.copyWith((message) => updates(message as AssistantRequest))
          as AssistantRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AssistantRequest create() => AssistantRequest._();
  @$core.override
  AssistantRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AssistantRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AssistantRequest>(create);
  static AssistantRequest? _defaultInstance;

  /// Provider id.
  @$pb.TagNumber(1)
  $core.String get providerId => $_getSZ(0);
  @$pb.TagNumber(1)
  set providerId($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasProviderId() => $_has(0);
  @$pb.TagNumber(1)
  void clearProviderId() => $_clearField(1);

  /// What to do.
  @$pb.TagNumber(2)
  AssistantTask get task => $_getN(1);
  @$pb.TagNumber(2)
  set task(AssistantTask value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasTask() => $_has(1);
  @$pb.TagNumber(2)
  void clearTask() => $_clearField(2);

  /// Open session whose catalog supplies schema context.
  @$pb.TagNumber(3)
  $core.String get sessionId => $_getSZ(2);
  @$pb.TagNumber(3)
  set sessionId($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasSessionId() => $_has(2);
  @$pb.TagNumber(3)
  void clearSessionId() => $_clearField(3);

  /// The user's question or instruction.
  @$pb.TagNumber(4)
  $core.String get prompt => $_getSZ(3);
  @$pb.TagNumber(4)
  set prompt($core.String value) => $_setString(3, value);
  @$pb.TagNumber(4)
  $core.bool hasPrompt() => $_has(3);
  @$pb.TagNumber(4)
  void clearPrompt() => $_clearField(4);

  /// Editor text; tables it references rank first in the schema context.
  @$pb.TagNumber(5)
  $core.String get queryText => $_getSZ(4);
  @$pb.TagNumber(5)
  set queryText($core.String value) => $_setString(4, value);
  @$pb.TagNumber(5)
  $core.bool hasQueryText() => $_has(4);
  @$pb.TagNumber(5)
  void clearQueryText() => $_clearField(5);

  /// Error text for ASSISTANT_TASK_FIX_ERROR.
  @$pb.TagNumber(6)
  $core.String get errorText => $_getSZ(5);
  @$pb.TagNumber(6)
  set errorText($core.String value) => $_setString(5, value);
  @$pb.TagNumber(6)
  $core.bool hasErrorText() => $_has(5);
  @$pb.TagNumber(6)
  void clearErrorText() => $_clearField(6);

  /// Plan from ExplainService for EXPLAIN and OPTIMIZE. Unset means none.
  @$pb.TagNumber(7)
  $1.Plan get plan => $_getN(6);
  @$pb.TagNumber(7)
  set plan($1.Plan value) => $_setField(7, value);
  @$pb.TagNumber(7)
  $core.bool hasPlan() => $_has(6);
  @$pb.TagNumber(7)
  void clearPlan() => $_clearField(7);
  @$pb.TagNumber(7)
  $1.Plan ensurePlan() => $_ensure(6);
}

/// PreviewContextRequest wraps the request to preview.
class PreviewContextRequest extends $pb.GeneratedMessage {
  factory PreviewContextRequest({
    AssistantRequest? request,
  }) {
    final result = create();
    if (request != null) result.request = request;
    return result;
  }

  PreviewContextRequest._();

  factory PreviewContextRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PreviewContextRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PreviewContextRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<AssistantRequest>(1, _omitFieldNames ? '' : 'request',
        subBuilder: AssistantRequest.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreviewContextRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreviewContextRequest copyWith(
          void Function(PreviewContextRequest) updates) =>
      super.copyWith((message) => updates(message as PreviewContextRequest))
          as PreviewContextRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PreviewContextRequest create() => PreviewContextRequest._();
  @$core.override
  PreviewContextRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PreviewContextRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PreviewContextRequest>(create);
  static PreviewContextRequest? _defaultInstance;

  /// Request as Generate would receive it.
  @$pb.TagNumber(1)
  AssistantRequest get request => $_getN(0);
  @$pb.TagNumber(1)
  set request(AssistantRequest value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRequest() => $_has(0);
  @$pb.TagNumber(1)
  void clearRequest() => $_clearField(1);
  @$pb.TagNumber(1)
  AssistantRequest ensureRequest() => $_ensure(0);
}

/// ContextSection is one titled part of the text sent to the provider.
class ContextSection extends $pb.GeneratedMessage {
  factory ContextSection({
    $core.String? title,
    $core.String? text,
  }) {
    final result = create();
    if (title != null) result.title = title;
    if (text != null) result.text = text;
    return result;
  }

  ContextSection._();

  factory ContextSection.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory ContextSection.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'ContextSection',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'title')
    ..aOS(2, _omitFieldNames ? '' : 'text')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ContextSection clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  ContextSection copyWith(void Function(ContextSection) updates) =>
      super.copyWith((message) => updates(message as ContextSection))
          as ContextSection;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static ContextSection create() => ContextSection._();
  @$core.override
  ContextSection createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static ContextSection getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<ContextSection>(create);
  static ContextSection? _defaultInstance;

  /// Section title, e.g. "Schema", "Query", "Error", "Plan".
  @$pb.TagNumber(1)
  $core.String get title => $_getSZ(0);
  @$pb.TagNumber(1)
  set title($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasTitle() => $_has(0);
  @$pb.TagNumber(1)
  void clearTitle() => $_clearField(1);

  /// Exact text sent.
  @$pb.TagNumber(2)
  $core.String get text => $_getSZ(1);
  @$pb.TagNumber(2)
  set text($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasText() => $_has(1);
  @$pb.TagNumber(2)
  void clearText() => $_clearField(2);
}

/// PreviewContextResponse is what Generate would send.
class PreviewContextResponse extends $pb.GeneratedMessage {
  factory PreviewContextResponse({
    $core.Iterable<ContextSection>? sections,
    $core.Iterable<$core.String>? tables,
    $core.int? estimatedTokens,
    $core.bool? local,
    AssistantError? error,
  }) {
    final result = create();
    if (sections != null) result.sections.addAll(sections);
    if (tables != null) result.tables.addAll(tables);
    if (estimatedTokens != null) result.estimatedTokens = estimatedTokens;
    if (local != null) result.local = local;
    if (error != null) result.error = error;
    return result;
  }

  PreviewContextResponse._();

  factory PreviewContextResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory PreviewContextResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'PreviewContextResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..pPM<ContextSection>(1, _omitFieldNames ? '' : 'sections',
        subBuilder: ContextSection.create)
    ..pPS(2, _omitFieldNames ? '' : 'tables')
    ..aI(3, _omitFieldNames ? '' : 'estimatedTokens',
        fieldType: $pb.PbFieldType.OU3)
    ..aOB(4, _omitFieldNames ? '' : 'local')
    ..aOM<AssistantError>(5, _omitFieldNames ? '' : 'error',
        subBuilder: AssistantError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreviewContextResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  PreviewContextResponse copyWith(
          void Function(PreviewContextResponse) updates) =>
      super.copyWith((message) => updates(message as PreviewContextResponse))
          as PreviewContextResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static PreviewContextResponse create() => PreviewContextResponse._();
  @$core.override
  PreviewContextResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static PreviewContextResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<PreviewContextResponse>(create);
  static PreviewContextResponse? _defaultInstance;

  /// Sections in send order.
  @$pb.TagNumber(1)
  $pb.PbList<ContextSection> get sections => $_getList(0);

  /// Qualified names of the tables included in the schema section.
  @$pb.TagNumber(2)
  $pb.PbList<$core.String> get tables => $_getList(1);

  /// Estimated input tokens.
  @$pb.TagNumber(3)
  $core.int get estimatedTokens => $_getIZ(2);
  @$pb.TagNumber(3)
  set estimatedTokens($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasEstimatedTokens() => $_has(2);
  @$pb.TagNumber(3)
  void clearEstimatedTokens() => $_clearField(3);

  /// The provider is on loopback, so nothing leaves the machine.
  @$pb.TagNumber(4)
  $core.bool get local => $_getBF(3);
  @$pb.TagNumber(4)
  set local($core.bool value) => $_setBool(3, value);
  @$pb.TagNumber(4)
  $core.bool hasLocal() => $_has(3);
  @$pb.TagNumber(4)
  void clearLocal() => $_clearField(4);

  /// Set when no preview could be built.
  @$pb.TagNumber(5)
  AssistantError get error => $_getN(4);
  @$pb.TagNumber(5)
  set error(AssistantError value) => $_setField(5, value);
  @$pb.TagNumber(5)
  $core.bool hasError() => $_has(4);
  @$pb.TagNumber(5)
  void clearError() => $_clearField(5);
  @$pb.TagNumber(5)
  AssistantError ensureError() => $_ensure(4);
}

/// GenerateRequest wraps the request to send.
class GenerateRequest extends $pb.GeneratedMessage {
  factory GenerateRequest({
    AssistantRequest? request,
  }) {
    final result = create();
    if (request != null) result.request = request;
    return result;
  }

  GenerateRequest._();

  factory GenerateRequest.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GenerateRequest.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GenerateRequest',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOM<AssistantRequest>(1, _omitFieldNames ? '' : 'request',
        subBuilder: AssistantRequest.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GenerateRequest clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GenerateRequest copyWith(void Function(GenerateRequest) updates) =>
      super.copyWith((message) => updates(message as GenerateRequest))
          as GenerateRequest;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GenerateRequest create() => GenerateRequest._();
  @$core.override
  GenerateRequest createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GenerateRequest getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GenerateRequest>(create);
  static GenerateRequest? _defaultInstance;

  /// Request to send.
  @$pb.TagNumber(1)
  AssistantRequest get request => $_getN(0);
  @$pb.TagNumber(1)
  set request(AssistantRequest value) => $_setField(1, value);
  @$pb.TagNumber(1)
  $core.bool hasRequest() => $_has(0);
  @$pb.TagNumber(1)
  void clearRequest() => $_clearField(1);
  @$pb.TagNumber(1)
  AssistantRequest ensureRequest() => $_ensure(0);
}

/// AssistantReply is the structured final answer.
class AssistantReply extends $pb.GeneratedMessage {
  factory AssistantReply({
    $core.String? sql,
    $core.String? explanation,
    $core.String? notes,
  }) {
    final result = create();
    if (sql != null) result.sql = sql;
    if (explanation != null) result.explanation = explanation;
    if (notes != null) result.notes = notes;
    return result;
  }

  AssistantReply._();

  factory AssistantReply.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AssistantReply.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AssistantReply',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aOS(1, _omitFieldNames ? '' : 'sql')
    ..aOS(2, _omitFieldNames ? '' : 'explanation')
    ..aOS(3, _omitFieldNames ? '' : 'notes')
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AssistantReply clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AssistantReply copyWith(void Function(AssistantReply) updates) =>
      super.copyWith((message) => updates(message as AssistantReply))
          as AssistantReply;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AssistantReply create() => AssistantReply._();
  @$core.override
  AssistantReply createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AssistantReply getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AssistantReply>(create);
  static AssistantReply? _defaultInstance;

  /// Proposed statement, shown as a diff. Empty for a pure explanation.
  @$pb.TagNumber(1)
  $core.String get sql => $_getSZ(0);
  @$pb.TagNumber(1)
  set sql($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasSql() => $_has(0);
  @$pb.TagNumber(1)
  void clearSql() => $_clearField(1);

  /// Explanation in prose.
  @$pb.TagNumber(2)
  $core.String get explanation => $_getSZ(1);
  @$pb.TagNumber(2)
  set explanation($core.String value) => $_setString(1, value);
  @$pb.TagNumber(2)
  $core.bool hasExplanation() => $_has(1);
  @$pb.TagNumber(2)
  void clearExplanation() => $_clearField(2);

  /// Optional caveats, e.g. assumptions about columns.
  @$pb.TagNumber(3)
  $core.String get notes => $_getSZ(2);
  @$pb.TagNumber(3)
  set notes($core.String value) => $_setString(2, value);
  @$pb.TagNumber(3)
  $core.bool hasNotes() => $_has(2);
  @$pb.TagNumber(3)
  void clearNotes() => $_clearField(3);
}

/// AssistantUsage reports token counts for the request.
class AssistantUsage extends $pb.GeneratedMessage {
  factory AssistantUsage({
    $core.int? inputTokens,
    $core.int? outputTokens,
    $core.int? cachedInputTokens,
    $core.int? firstTokenMs,
  }) {
    final result = create();
    if (inputTokens != null) result.inputTokens = inputTokens;
    if (outputTokens != null) result.outputTokens = outputTokens;
    if (cachedInputTokens != null) result.cachedInputTokens = cachedInputTokens;
    if (firstTokenMs != null) result.firstTokenMs = firstTokenMs;
    return result;
  }

  AssistantUsage._();

  factory AssistantUsage.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory AssistantUsage.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'AssistantUsage',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..aI(1, _omitFieldNames ? '' : 'inputTokens',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(2, _omitFieldNames ? '' : 'outputTokens',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(3, _omitFieldNames ? '' : 'cachedInputTokens',
        fieldType: $pb.PbFieldType.OU3)
    ..aI(4, _omitFieldNames ? '' : 'firstTokenMs',
        fieldType: $pb.PbFieldType.OU3)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AssistantUsage clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  AssistantUsage copyWith(void Function(AssistantUsage) updates) =>
      super.copyWith((message) => updates(message as AssistantUsage))
          as AssistantUsage;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static AssistantUsage create() => AssistantUsage._();
  @$core.override
  AssistantUsage createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static AssistantUsage getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<AssistantUsage>(create);
  static AssistantUsage? _defaultInstance;

  /// Input tokens billed.
  @$pb.TagNumber(1)
  $core.int get inputTokens => $_getIZ(0);
  @$pb.TagNumber(1)
  set inputTokens($core.int value) => $_setUnsignedInt32(0, value);
  @$pb.TagNumber(1)
  $core.bool hasInputTokens() => $_has(0);
  @$pb.TagNumber(1)
  void clearInputTokens() => $_clearField(1);

  /// Output tokens billed.
  @$pb.TagNumber(2)
  $core.int get outputTokens => $_getIZ(1);
  @$pb.TagNumber(2)
  set outputTokens($core.int value) => $_setUnsignedInt32(1, value);
  @$pb.TagNumber(2)
  $core.bool hasOutputTokens() => $_has(1);
  @$pb.TagNumber(2)
  void clearOutputTokens() => $_clearField(2);

  /// Input tokens served from the provider's prompt cache.
  @$pb.TagNumber(3)
  $core.int get cachedInputTokens => $_getIZ(2);
  @$pb.TagNumber(3)
  set cachedInputTokens($core.int value) => $_setUnsignedInt32(2, value);
  @$pb.TagNumber(3)
  $core.bool hasCachedInputTokens() => $_has(2);
  @$pb.TagNumber(3)
  void clearCachedInputTokens() => $_clearField(3);

  /// Milliseconds from send to the first delta.
  @$pb.TagNumber(4)
  $core.int get firstTokenMs => $_getIZ(3);
  @$pb.TagNumber(4)
  set firstTokenMs($core.int value) => $_setUnsignedInt32(3, value);
  @$pb.TagNumber(4)
  $core.bool hasFirstTokenMs() => $_has(3);
  @$pb.TagNumber(4)
  void clearFirstTokenMs() => $_clearField(4);
}

enum GenerateResponse_Event { delta, final_2, usage, error, notSet }

/// GenerateResponse is one event of the reply stream: deltas, then final and
/// usage, or error.
class GenerateResponse extends $pb.GeneratedMessage {
  factory GenerateResponse({
    $core.String? delta,
    AssistantReply? final_2,
    AssistantUsage? usage,
    AssistantError? error,
  }) {
    final result = create();
    if (delta != null) result.delta = delta;
    if (final_2 != null) result.final_2 = final_2;
    if (usage != null) result.usage = usage;
    if (error != null) result.error = error;
    return result;
  }

  GenerateResponse._();

  factory GenerateResponse.fromBuffer($core.List<$core.int> data,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromBuffer(data, registry);
  factory GenerateResponse.fromJson($core.String json,
          [$pb.ExtensionRegistry registry = $pb.ExtensionRegistry.EMPTY]) =>
      create()..mergeFromJson(json, registry);

  static const $core.Map<$core.int, GenerateResponse_Event>
      _GenerateResponse_EventByTag = {
    1: GenerateResponse_Event.delta,
    2: GenerateResponse_Event.final_2,
    3: GenerateResponse_Event.usage,
    4: GenerateResponse_Event.error,
    0: GenerateResponse_Event.notSet
  };
  static final $pb.BuilderInfo _i = $pb.BuilderInfo(
      _omitMessageNames ? '' : 'GenerateResponse',
      package: const $pb.PackageName(_omitMessageNames ? '' : 'queravue.v1'),
      createEmptyInstance: create)
    ..oo(0, [1, 2, 3, 4])
    ..aOS(1, _omitFieldNames ? '' : 'delta')
    ..aOM<AssistantReply>(2, _omitFieldNames ? '' : 'final',
        subBuilder: AssistantReply.create)
    ..aOM<AssistantUsage>(3, _omitFieldNames ? '' : 'usage',
        subBuilder: AssistantUsage.create)
    ..aOM<AssistantError>(4, _omitFieldNames ? '' : 'error',
        subBuilder: AssistantError.create)
    ..hasRequiredFields = false;

  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GenerateResponse clone() => deepCopy();
  @$core.Deprecated('See https://github.com/google/protobuf.dart/issues/998.')
  GenerateResponse copyWith(void Function(GenerateResponse) updates) =>
      super.copyWith((message) => updates(message as GenerateResponse))
          as GenerateResponse;

  @$core.override
  $pb.BuilderInfo get info_ => _i;

  @$core.pragma('dart2js:noInline')
  static GenerateResponse create() => GenerateResponse._();
  @$core.override
  GenerateResponse createEmptyInstance() => create();
  @$core.pragma('dart2js:noInline')
  static GenerateResponse getDefault() => _defaultInstance ??=
      $pb.GeneratedMessage.$_defaultFor<GenerateResponse>(create);
  static GenerateResponse? _defaultInstance;

  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  GenerateResponse_Event whichEvent() =>
      _GenerateResponse_EventByTag[$_whichOneof(0)]!;
  @$pb.TagNumber(1)
  @$pb.TagNumber(2)
  @$pb.TagNumber(3)
  @$pb.TagNumber(4)
  void clearEvent() => $_clearField($_whichOneof(0));

  /// Next chunk of streamed text.
  @$pb.TagNumber(1)
  $core.String get delta => $_getSZ(0);
  @$pb.TagNumber(1)
  set delta($core.String value) => $_setString(0, value);
  @$pb.TagNumber(1)
  $core.bool hasDelta() => $_has(0);
  @$pb.TagNumber(1)
  void clearDelta() => $_clearField(1);

  /// The parsed structured reply.
  @$pb.TagNumber(2)
  AssistantReply get final_2 => $_getN(1);
  @$pb.TagNumber(2)
  set final_2(AssistantReply value) => $_setField(2, value);
  @$pb.TagNumber(2)
  $core.bool hasFinal_2() => $_has(1);
  @$pb.TagNumber(2)
  void clearFinal_2() => $_clearField(2);
  @$pb.TagNumber(2)
  AssistantReply ensureFinal_2() => $_ensure(1);

  /// Token counts, sent once after final.
  @$pb.TagNumber(3)
  AssistantUsage get usage => $_getN(2);
  @$pb.TagNumber(3)
  set usage(AssistantUsage value) => $_setField(3, value);
  @$pb.TagNumber(3)
  $core.bool hasUsage() => $_has(2);
  @$pb.TagNumber(3)
  void clearUsage() => $_clearField(3);
  @$pb.TagNumber(3)
  AssistantUsage ensureUsage() => $_ensure(2);

  /// Terminal failure; no further events follow.
  @$pb.TagNumber(4)
  AssistantError get error => $_getN(3);
  @$pb.TagNumber(4)
  set error(AssistantError value) => $_setField(4, value);
  @$pb.TagNumber(4)
  $core.bool hasError() => $_has(3);
  @$pb.TagNumber(4)
  void clearError() => $_clearField(4);
  @$pb.TagNumber(4)
  AssistantError ensureError() => $_ensure(3);
}

const $core.bool _omitFieldNames =
    $core.bool.fromEnvironment('protobuf.omit_field_names');
const $core.bool _omitMessageNames =
    $core.bool.fromEnvironment('protobuf.omit_message_names');
