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

/// AssistantProviderKind selects the provider API.
class AssistantProviderKind extends $pb.ProtobufEnum {
  /// Not set; rejected on save.
  static const AssistantProviderKind ASSISTANT_PROVIDER_KIND_UNSPECIFIED =
      AssistantProviderKind._(
          0, _omitEnumNames ? '' : 'ASSISTANT_PROVIDER_KIND_UNSPECIFIED');

  /// Anthropic Messages API through the official Go SDK.
  static const AssistantProviderKind ASSISTANT_PROVIDER_KIND_ANTHROPIC =
      AssistantProviderKind._(
          1, _omitEnumNames ? '' : 'ASSISTANT_PROVIDER_KIND_ANTHROPIC');

  /// OpenAI-compatible chat completions (OpenAI, OpenRouter, LM Studio, vLLM).
  static const AssistantProviderKind ASSISTANT_PROVIDER_KIND_OPENAI_COMPATIBLE =
      AssistantProviderKind._(
          2, _omitEnumNames ? '' : 'ASSISTANT_PROVIDER_KIND_OPENAI_COMPATIBLE');

  /// Ollama: an OpenAI-compatible preset at http://localhost:11434/v1 with no
  /// key, models listed from /api/tags.
  static const AssistantProviderKind ASSISTANT_PROVIDER_KIND_OLLAMA =
      AssistantProviderKind._(
          3, _omitEnumNames ? '' : 'ASSISTANT_PROVIDER_KIND_OLLAMA');

  static const $core.List<AssistantProviderKind> values =
      <AssistantProviderKind>[
    ASSISTANT_PROVIDER_KIND_UNSPECIFIED,
    ASSISTANT_PROVIDER_KIND_ANTHROPIC,
    ASSISTANT_PROVIDER_KIND_OPENAI_COMPATIBLE,
    ASSISTANT_PROVIDER_KIND_OLLAMA,
  ];

  static final $core.List<AssistantProviderKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 3);
  static AssistantProviderKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AssistantProviderKind._(super.value, super.name);
}

/// AssistantErrorKind classifies an assistant failure.
class AssistantErrorKind extends $pb.ProtobufEnum {
  /// Unclassified failure.
  static const AssistantErrorKind ASSISTANT_ERROR_KIND_UNSPECIFIED =
      AssistantErrorKind._(
          0, _omitEnumNames ? '' : 'ASSISTANT_ERROR_KIND_UNSPECIFIED');

  /// The provider rejected the key.
  static const AssistantErrorKind ASSISTANT_ERROR_KIND_AUTH =
      AssistantErrorKind._(
          1, _omitEnumNames ? '' : 'ASSISTANT_ERROR_KIND_AUTH');

  /// The provider throttled the request.
  static const AssistantErrorKind ASSISTANT_ERROR_KIND_RATE_LIMITED =
      AssistantErrorKind._(
          2, _omitEnumNames ? '' : 'ASSISTANT_ERROR_KIND_RATE_LIMITED');

  /// The model declined to answer.
  static const AssistantErrorKind ASSISTANT_ERROR_KIND_REFUSED =
      AssistantErrorKind._(
          3, _omitEnumNames ? '' : 'ASSISTANT_ERROR_KIND_REFUSED');

  /// The request is over the model's context window.
  static const AssistantErrorKind ASSISTANT_ERROR_KIND_CONTEXT_TOO_LARGE =
      AssistantErrorKind._(
          4, _omitEnumNames ? '' : 'ASSISTANT_ERROR_KIND_CONTEXT_TOO_LARGE');

  /// The provider could not be reached.
  static const AssistantErrorKind ASSISTANT_ERROR_KIND_UNREACHABLE =
      AssistantErrorKind._(
          5, _omitEnumNames ? '' : 'ASSISTANT_ERROR_KIND_UNREACHABLE');

  /// The reply did not match the structured reply schema.
  static const AssistantErrorKind ASSISTANT_ERROR_KIND_INVALID_REPLY =
      AssistantErrorKind._(
          6, _omitEnumNames ? '' : 'ASSISTANT_ERROR_KIND_INVALID_REPLY');

  /// The provider id does not exist.
  static const AssistantErrorKind ASSISTANT_ERROR_KIND_PROVIDER_NOT_FOUND =
      AssistantErrorKind._(
          7, _omitEnumNames ? '' : 'ASSISTANT_ERROR_KIND_PROVIDER_NOT_FOUND');

  /// The provider config breaks a rule; message names the field.
  static const AssistantErrorKind ASSISTANT_ERROR_KIND_INVALID =
      AssistantErrorKind._(
          8, _omitEnumNames ? '' : 'ASSISTANT_ERROR_KIND_INVALID');

  static const $core.List<AssistantErrorKind> values = <AssistantErrorKind>[
    ASSISTANT_ERROR_KIND_UNSPECIFIED,
    ASSISTANT_ERROR_KIND_AUTH,
    ASSISTANT_ERROR_KIND_RATE_LIMITED,
    ASSISTANT_ERROR_KIND_REFUSED,
    ASSISTANT_ERROR_KIND_CONTEXT_TOO_LARGE,
    ASSISTANT_ERROR_KIND_UNREACHABLE,
    ASSISTANT_ERROR_KIND_INVALID_REPLY,
    ASSISTANT_ERROR_KIND_PROVIDER_NOT_FOUND,
    ASSISTANT_ERROR_KIND_INVALID,
  ];

  static final $core.List<AssistantErrorKind?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 8);
  static AssistantErrorKind? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AssistantErrorKind._(super.value, super.name);
}

/// AssistantTask selects what the assistant is asked to do.
class AssistantTask extends $pb.ProtobufEnum {
  /// Not set; rejected.
  static const AssistantTask ASSISTANT_TASK_UNSPECIFIED =
      AssistantTask._(0, _omitEnumNames ? '' : 'ASSISTANT_TASK_UNSPECIFIED');

  /// Turn the prompt into a SQL or MQL statement.
  static const AssistantTask ASSISTANT_TASK_GENERATE_QUERY =
      AssistantTask._(1, _omitEnumNames ? '' : 'ASSISTANT_TASK_GENERATE_QUERY');

  /// Explain query_text, using plan when given.
  static const AssistantTask ASSISTANT_TASK_EXPLAIN =
      AssistantTask._(2, _omitEnumNames ? '' : 'ASSISTANT_TASK_EXPLAIN');

  /// Suggest a faster form of query_text, using plan when given.
  static const AssistantTask ASSISTANT_TASK_OPTIMIZE =
      AssistantTask._(3, _omitEnumNames ? '' : 'ASSISTANT_TASK_OPTIMIZE');

  /// Fix query_text given error_text.
  static const AssistantTask ASSISTANT_TASK_FIX_ERROR =
      AssistantTask._(4, _omitEnumNames ? '' : 'ASSISTANT_TASK_FIX_ERROR');

  static const $core.List<AssistantTask> values = <AssistantTask>[
    ASSISTANT_TASK_UNSPECIFIED,
    ASSISTANT_TASK_GENERATE_QUERY,
    ASSISTANT_TASK_EXPLAIN,
    ASSISTANT_TASK_OPTIMIZE,
    ASSISTANT_TASK_FIX_ERROR,
  ];

  static final $core.List<AssistantTask?> _byValue =
      $pb.ProtobufEnum.$_initByValueList(values, 4);
  static AssistantTask? valueOf($core.int value) =>
      value < 0 || value >= _byValue.length ? null : _byValue[value];

  const AssistantTask._(super.value, super.name);
}

const $core.bool _omitEnumNames =
    $core.bool.fromEnvironment('protobuf.omit_enum_names');
