// This is a generated file - do not edit.
//
// Generated from queravue/v1/assistant.proto.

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

@$core.Deprecated('Use assistantProviderKindDescriptor instead')
const AssistantProviderKind$json = {
  '1': 'AssistantProviderKind',
  '2': [
    {'1': 'ASSISTANT_PROVIDER_KIND_UNSPECIFIED', '2': 0},
    {'1': 'ASSISTANT_PROVIDER_KIND_ANTHROPIC', '2': 1},
    {'1': 'ASSISTANT_PROVIDER_KIND_OPENAI_COMPATIBLE', '2': 2},
    {'1': 'ASSISTANT_PROVIDER_KIND_OLLAMA', '2': 3},
  ],
};

/// Descriptor for `AssistantProviderKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List assistantProviderKindDescriptor = $convert.base64Decode(
    'ChVBc3Npc3RhbnRQcm92aWRlcktpbmQSJwojQVNTSVNUQU5UX1BST1ZJREVSX0tJTkRfVU5TUE'
    'VDSUZJRUQQABIlCiFBU1NJU1RBTlRfUFJPVklERVJfS0lORF9BTlRIUk9QSUMQARItCilBU1NJ'
    'U1RBTlRfUFJPVklERVJfS0lORF9PUEVOQUlfQ09NUEFUSUJMRRACEiIKHkFTU0lTVEFOVF9QUk'
    '9WSURFUl9LSU5EX09MTEFNQRAD');

@$core.Deprecated('Use assistantErrorKindDescriptor instead')
const AssistantErrorKind$json = {
  '1': 'AssistantErrorKind',
  '2': [
    {'1': 'ASSISTANT_ERROR_KIND_UNSPECIFIED', '2': 0},
    {'1': 'ASSISTANT_ERROR_KIND_AUTH', '2': 1},
    {'1': 'ASSISTANT_ERROR_KIND_RATE_LIMITED', '2': 2},
    {'1': 'ASSISTANT_ERROR_KIND_REFUSED', '2': 3},
    {'1': 'ASSISTANT_ERROR_KIND_CONTEXT_TOO_LARGE', '2': 4},
    {'1': 'ASSISTANT_ERROR_KIND_UNREACHABLE', '2': 5},
    {'1': 'ASSISTANT_ERROR_KIND_INVALID_REPLY', '2': 6},
    {'1': 'ASSISTANT_ERROR_KIND_PROVIDER_NOT_FOUND', '2': 7},
    {'1': 'ASSISTANT_ERROR_KIND_INVALID', '2': 8},
  ],
};

/// Descriptor for `AssistantErrorKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List assistantErrorKindDescriptor = $convert.base64Decode(
    'ChJBc3Npc3RhbnRFcnJvcktpbmQSJAogQVNTSVNUQU5UX0VSUk9SX0tJTkRfVU5TUEVDSUZJRU'
    'QQABIdChlBU1NJU1RBTlRfRVJST1JfS0lORF9BVVRIEAESJQohQVNTSVNUQU5UX0VSUk9SX0tJ'
    'TkRfUkFURV9MSU1JVEVEEAISIAocQVNTSVNUQU5UX0VSUk9SX0tJTkRfUkVGVVNFRBADEioKJk'
    'FTU0lTVEFOVF9FUlJPUl9LSU5EX0NPTlRFWFRfVE9PX0xBUkdFEAQSJAogQVNTSVNUQU5UX0VS'
    'Uk9SX0tJTkRfVU5SRUFDSEFCTEUQBRImCiJBU1NJU1RBTlRfRVJST1JfS0lORF9JTlZBTElEX1'
    'JFUExZEAYSKwonQVNTSVNUQU5UX0VSUk9SX0tJTkRfUFJPVklERVJfTk9UX0ZPVU5EEAcSIAoc'
    'QVNTSVNUQU5UX0VSUk9SX0tJTkRfSU5WQUxJRBAI');

@$core.Deprecated('Use assistantTaskDescriptor instead')
const AssistantTask$json = {
  '1': 'AssistantTask',
  '2': [
    {'1': 'ASSISTANT_TASK_UNSPECIFIED', '2': 0},
    {'1': 'ASSISTANT_TASK_GENERATE_QUERY', '2': 1},
    {'1': 'ASSISTANT_TASK_EXPLAIN', '2': 2},
    {'1': 'ASSISTANT_TASK_OPTIMIZE', '2': 3},
    {'1': 'ASSISTANT_TASK_FIX_ERROR', '2': 4},
  ],
};

/// Descriptor for `AssistantTask`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List assistantTaskDescriptor = $convert.base64Decode(
    'Cg1Bc3Npc3RhbnRUYXNrEh4KGkFTU0lTVEFOVF9UQVNLX1VOU1BFQ0lGSUVEEAASIQodQVNTSV'
    'NUQU5UX1RBU0tfR0VORVJBVEVfUVVFUlkQARIaChZBU1NJU1RBTlRfVEFTS19FWFBMQUlOEAIS'
    'GwoXQVNTSVNUQU5UX1RBU0tfT1BUSU1JWkUQAxIcChhBU1NJU1RBTlRfVEFTS19GSVhfRVJST1'
    'IQBA==');

@$core.Deprecated('Use assistantErrorDescriptor instead')
const AssistantError$json = {
  '1': 'AssistantError',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.AssistantErrorKind',
      '10': 'kind'
    },
    {'1': 'message', '3': 2, '4': 1, '5': 9, '10': 'message'},
    {'1': 'hint', '3': 3, '4': 1, '5': 9, '10': 'hint'},
  ],
};

/// Descriptor for `AssistantError`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List assistantErrorDescriptor = $convert.base64Decode(
    'Cg5Bc3Npc3RhbnRFcnJvchIzCgRraW5kGAEgASgOMh8ucXVlcmF2dWUudjEuQXNzaXN0YW50RX'
    'Jyb3JLaW5kUgRraW5kEhgKB21lc3NhZ2UYAiABKAlSB21lc3NhZ2USEgoEaGludBgDIAEoCVIE'
    'aGludA==');

@$core.Deprecated('Use assistantProviderDescriptor instead')
const AssistantProvider$json = {
  '1': 'AssistantProvider',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'name', '3': 2, '4': 1, '5': 9, '10': 'name'},
    {
      '1': 'kind',
      '3': 3,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.AssistantProviderKind',
      '10': 'kind'
    },
    {'1': 'base_url', '3': 4, '4': 1, '5': 9, '10': 'baseUrl'},
    {'1': 'model', '3': 5, '4': 1, '5': 9, '10': 'model'},
    {'1': 'effort', '3': 6, '4': 1, '5': 9, '10': 'effort'},
    {
      '1': 'temperature',
      '3': 7,
      '4': 1,
      '5': 1,
      '9': 0,
      '10': 'temperature',
      '17': true
    },
    {'1': 'has_api_key', '3': 8, '4': 1, '5': 8, '10': 'hasApiKey'},
    {'1': 'local', '3': 9, '4': 1, '5': 8, '10': 'local'},
  ],
  '8': [
    {'1': '_temperature'},
  ],
};

/// Descriptor for `AssistantProvider`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List assistantProviderDescriptor = $convert.base64Decode(
    'ChFBc3Npc3RhbnRQcm92aWRlchIOCgJpZBgBIAEoCVICaWQSEgoEbmFtZRgCIAEoCVIEbmFtZR'
    'I2CgRraW5kGAMgASgOMiIucXVlcmF2dWUudjEuQXNzaXN0YW50UHJvdmlkZXJLaW5kUgRraW5k'
    'EhkKCGJhc2VfdXJsGAQgASgJUgdiYXNlVXJsEhQKBW1vZGVsGAUgASgJUgVtb2RlbBIWCgZlZm'
    'ZvcnQYBiABKAlSBmVmZm9ydBIlCgt0ZW1wZXJhdHVyZRgHIAEoAUgAUgt0ZW1wZXJhdHVyZYgB'
    'ARIeCgtoYXNfYXBpX2tleRgIIAEoCFIJaGFzQXBpS2V5EhQKBWxvY2FsGAkgASgIUgVsb2NhbE'
    'IOCgxfdGVtcGVyYXR1cmU=');

@$core.Deprecated('Use listProvidersRequestDescriptor instead')
const ListProvidersRequest$json = {
  '1': 'ListProvidersRequest',
};

/// Descriptor for `ListProvidersRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listProvidersRequestDescriptor =
    $convert.base64Decode('ChRMaXN0UHJvdmlkZXJzUmVxdWVzdA==');

@$core.Deprecated('Use listProvidersResponseDescriptor instead')
const ListProvidersResponse$json = {
  '1': 'ListProvidersResponse',
  '2': [
    {
      '1': 'providers',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.AssistantProvider',
      '10': 'providers'
    },
  ],
};

/// Descriptor for `ListProvidersResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listProvidersResponseDescriptor = $convert.base64Decode(
    'ChVMaXN0UHJvdmlkZXJzUmVzcG9uc2USPAoJcHJvdmlkZXJzGAEgAygLMh4ucXVlcmF2dWUudj'
    'EuQXNzaXN0YW50UHJvdmlkZXJSCXByb3ZpZGVycw==');

@$core.Deprecated('Use saveProviderRequestDescriptor instead')
const SaveProviderRequest$json = {
  '1': 'SaveProviderRequest',
  '2': [
    {
      '1': 'provider',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AssistantProvider',
      '10': 'provider'
    },
    {
      '1': 'api_key',
      '3': 2,
      '4': 1,
      '5': 9,
      '9': 0,
      '10': 'apiKey',
      '17': true
    },
    {'1': 'clear_api_key', '3': 3, '4': 1, '5': 8, '10': 'clearApiKey'},
  ],
  '8': [
    {'1': '_api_key'},
  ],
};

/// Descriptor for `SaveProviderRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List saveProviderRequestDescriptor = $convert.base64Decode(
    'ChNTYXZlUHJvdmlkZXJSZXF1ZXN0EjoKCHByb3ZpZGVyGAEgASgLMh4ucXVlcmF2dWUudjEuQX'
    'NzaXN0YW50UHJvdmlkZXJSCHByb3ZpZGVyEhwKB2FwaV9rZXkYAiABKAlIAFIGYXBpS2V5iAEB'
    'EiIKDWNsZWFyX2FwaV9rZXkYAyABKAhSC2NsZWFyQXBpS2V5QgoKCF9hcGlfa2V5');

@$core.Deprecated('Use saveProviderResponseDescriptor instead')
const SaveProviderResponse$json = {
  '1': 'SaveProviderResponse',
  '2': [
    {
      '1': 'provider',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AssistantProvider',
      '10': 'provider'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AssistantError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `SaveProviderResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List saveProviderResponseDescriptor = $convert.base64Decode(
    'ChRTYXZlUHJvdmlkZXJSZXNwb25zZRI6Cghwcm92aWRlchgBIAEoCzIeLnF1ZXJhdnVlLnYxLk'
    'Fzc2lzdGFudFByb3ZpZGVyUghwcm92aWRlchIxCgVlcnJvchgCIAEoCzIbLnF1ZXJhdnVlLnYx'
    'LkFzc2lzdGFudEVycm9yUgVlcnJvcg==');

@$core.Deprecated('Use deleteProviderRequestDescriptor instead')
const DeleteProviderRequest$json = {
  '1': 'DeleteProviderRequest',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
  ],
};

/// Descriptor for `DeleteProviderRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteProviderRequestDescriptor = $convert
    .base64Decode('ChVEZWxldGVQcm92aWRlclJlcXVlc3QSDgoCaWQYASABKAlSAmlk');

@$core.Deprecated('Use deleteProviderResponseDescriptor instead')
const DeleteProviderResponse$json = {
  '1': 'DeleteProviderResponse',
  '2': [
    {
      '1': 'error',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AssistantError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `DeleteProviderResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List deleteProviderResponseDescriptor =
    $convert.base64Decode(
        'ChZEZWxldGVQcm92aWRlclJlc3BvbnNlEjEKBWVycm9yGAEgASgLMhsucXVlcmF2dWUudjEuQX'
        'NzaXN0YW50RXJyb3JSBWVycm9y');

@$core.Deprecated('Use testProviderRequestDescriptor instead')
const TestProviderRequest$json = {
  '1': 'TestProviderRequest',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
  ],
};

/// Descriptor for `TestProviderRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List testProviderRequestDescriptor = $convert
    .base64Decode('ChNUZXN0UHJvdmlkZXJSZXF1ZXN0Eg4KAmlkGAEgASgJUgJpZA==');

@$core.Deprecated('Use testProviderResponseDescriptor instead')
const TestProviderResponse$json = {
  '1': 'TestProviderResponse',
  '2': [
    {'1': 'ok', '3': 1, '4': 1, '5': 8, '10': 'ok'},
    {'1': 'latency_ms', '3': 2, '4': 1, '5': 13, '10': 'latencyMs'},
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AssistantError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `TestProviderResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List testProviderResponseDescriptor = $convert.base64Decode(
    'ChRUZXN0UHJvdmlkZXJSZXNwb25zZRIOCgJvaxgBIAEoCFICb2sSHQoKbGF0ZW5jeV9tcxgCIA'
    'EoDVIJbGF0ZW5jeU1zEjEKBWVycm9yGAMgASgLMhsucXVlcmF2dWUudjEuQXNzaXN0YW50RXJy'
    'b3JSBWVycm9y');

@$core.Deprecated('Use listModelsRequestDescriptor instead')
const ListModelsRequest$json = {
  '1': 'ListModelsRequest',
  '2': [
    {'1': 'provider_id', '3': 1, '4': 1, '5': 9, '10': 'providerId'},
  ],
};

/// Descriptor for `ListModelsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listModelsRequestDescriptor = $convert.base64Decode(
    'ChFMaXN0TW9kZWxzUmVxdWVzdBIfCgtwcm92aWRlcl9pZBgBIAEoCVIKcHJvdmlkZXJJZA==');

@$core.Deprecated('Use assistantModelDescriptor instead')
const AssistantModel$json = {
  '1': 'AssistantModel',
  '2': [
    {'1': 'id', '3': 1, '4': 1, '5': 9, '10': 'id'},
    {'1': 'display_name', '3': 2, '4': 1, '5': 9, '10': 'displayName'},
  ],
};

/// Descriptor for `AssistantModel`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List assistantModelDescriptor = $convert.base64Decode(
    'Cg5Bc3Npc3RhbnRNb2RlbBIOCgJpZBgBIAEoCVICaWQSIQoMZGlzcGxheV9uYW1lGAIgASgJUg'
    'tkaXNwbGF5TmFtZQ==');

@$core.Deprecated('Use listModelsResponseDescriptor instead')
const ListModelsResponse$json = {
  '1': 'ListModelsResponse',
  '2': [
    {
      '1': 'models',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.AssistantModel',
      '10': 'models'
    },
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AssistantError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `ListModelsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listModelsResponseDescriptor = $convert.base64Decode(
    'ChJMaXN0TW9kZWxzUmVzcG9uc2USMwoGbW9kZWxzGAEgAygLMhsucXVlcmF2dWUudjEuQXNzaX'
    'N0YW50TW9kZWxSBm1vZGVscxIxCgVlcnJvchgCIAEoCzIbLnF1ZXJhdnVlLnYxLkFzc2lzdGFu'
    'dEVycm9yUgVlcnJvcg==');

@$core.Deprecated('Use assistantRequestDescriptor instead')
const AssistantRequest$json = {
  '1': 'AssistantRequest',
  '2': [
    {'1': 'provider_id', '3': 1, '4': 1, '5': 9, '10': 'providerId'},
    {
      '1': 'task',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.AssistantTask',
      '10': 'task'
    },
    {'1': 'session_id', '3': 3, '4': 1, '5': 9, '10': 'sessionId'},
    {'1': 'prompt', '3': 4, '4': 1, '5': 9, '10': 'prompt'},
    {'1': 'query_text', '3': 5, '4': 1, '5': 9, '10': 'queryText'},
    {'1': 'error_text', '3': 6, '4': 1, '5': 9, '10': 'errorText'},
    {
      '1': 'plan',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.Plan',
      '10': 'plan'
    },
  ],
};

/// Descriptor for `AssistantRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List assistantRequestDescriptor = $convert.base64Decode(
    'ChBBc3Npc3RhbnRSZXF1ZXN0Eh8KC3Byb3ZpZGVyX2lkGAEgASgJUgpwcm92aWRlcklkEi4KBH'
    'Rhc2sYAiABKA4yGi5xdWVyYXZ1ZS52MS5Bc3Npc3RhbnRUYXNrUgR0YXNrEh0KCnNlc3Npb25f'
    'aWQYAyABKAlSCXNlc3Npb25JZBIWCgZwcm9tcHQYBCABKAlSBnByb21wdBIdCgpxdWVyeV90ZX'
    'h0GAUgASgJUglxdWVyeVRleHQSHQoKZXJyb3JfdGV4dBgGIAEoCVIJZXJyb3JUZXh0EiUKBHBs'
    'YW4YByABKAsyES5xdWVyYXZ1ZS52MS5QbGFuUgRwbGFu');

@$core.Deprecated('Use previewContextRequestDescriptor instead')
const PreviewContextRequest$json = {
  '1': 'PreviewContextRequest',
  '2': [
    {
      '1': 'request',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AssistantRequest',
      '10': 'request'
    },
  ],
};

/// Descriptor for `PreviewContextRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List previewContextRequestDescriptor = $convert.base64Decode(
    'ChVQcmV2aWV3Q29udGV4dFJlcXVlc3QSNwoHcmVxdWVzdBgBIAEoCzIdLnF1ZXJhdnVlLnYxLk'
    'Fzc2lzdGFudFJlcXVlc3RSB3JlcXVlc3Q=');

@$core.Deprecated('Use contextSectionDescriptor instead')
const ContextSection$json = {
  '1': 'ContextSection',
  '2': [
    {'1': 'title', '3': 1, '4': 1, '5': 9, '10': 'title'},
    {'1': 'text', '3': 2, '4': 1, '5': 9, '10': 'text'},
  ],
};

/// Descriptor for `ContextSection`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List contextSectionDescriptor = $convert.base64Decode(
    'Cg5Db250ZXh0U2VjdGlvbhIUCgV0aXRsZRgBIAEoCVIFdGl0bGUSEgoEdGV4dBgCIAEoCVIEdG'
    'V4dA==');

@$core.Deprecated('Use previewContextResponseDescriptor instead')
const PreviewContextResponse$json = {
  '1': 'PreviewContextResponse',
  '2': [
    {
      '1': 'sections',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.ContextSection',
      '10': 'sections'
    },
    {'1': 'tables', '3': 2, '4': 3, '5': 9, '10': 'tables'},
    {'1': 'estimated_tokens', '3': 3, '4': 1, '5': 13, '10': 'estimatedTokens'},
    {'1': 'local', '3': 4, '4': 1, '5': 8, '10': 'local'},
    {
      '1': 'error',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AssistantError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `PreviewContextResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List previewContextResponseDescriptor = $convert.base64Decode(
    'ChZQcmV2aWV3Q29udGV4dFJlc3BvbnNlEjcKCHNlY3Rpb25zGAEgAygLMhsucXVlcmF2dWUudj'
    'EuQ29udGV4dFNlY3Rpb25SCHNlY3Rpb25zEhYKBnRhYmxlcxgCIAMoCVIGdGFibGVzEikKEGVz'
    'dGltYXRlZF90b2tlbnMYAyABKA1SD2VzdGltYXRlZFRva2VucxIUCgVsb2NhbBgEIAEoCFIFbG'
    '9jYWwSMQoFZXJyb3IYBSABKAsyGy5xdWVyYXZ1ZS52MS5Bc3Npc3RhbnRFcnJvclIFZXJyb3I=');

@$core.Deprecated('Use generateRequestDescriptor instead')
const GenerateRequest$json = {
  '1': 'GenerateRequest',
  '2': [
    {
      '1': 'request',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AssistantRequest',
      '10': 'request'
    },
  ],
};

/// Descriptor for `GenerateRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List generateRequestDescriptor = $convert.base64Decode(
    'Cg9HZW5lcmF0ZVJlcXVlc3QSNwoHcmVxdWVzdBgBIAEoCzIdLnF1ZXJhdnVlLnYxLkFzc2lzdG'
    'FudFJlcXVlc3RSB3JlcXVlc3Q=');

@$core.Deprecated('Use assistantReplyDescriptor instead')
const AssistantReply$json = {
  '1': 'AssistantReply',
  '2': [
    {'1': 'sql', '3': 1, '4': 1, '5': 9, '10': 'sql'},
    {'1': 'explanation', '3': 2, '4': 1, '5': 9, '10': 'explanation'},
    {'1': 'notes', '3': 3, '4': 1, '5': 9, '10': 'notes'},
  ],
};

/// Descriptor for `AssistantReply`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List assistantReplyDescriptor = $convert.base64Decode(
    'Cg5Bc3Npc3RhbnRSZXBseRIQCgNzcWwYASABKAlSA3NxbBIgCgtleHBsYW5hdGlvbhgCIAEoCV'
    'ILZXhwbGFuYXRpb24SFAoFbm90ZXMYAyABKAlSBW5vdGVz');

@$core.Deprecated('Use assistantUsageDescriptor instead')
const AssistantUsage$json = {
  '1': 'AssistantUsage',
  '2': [
    {'1': 'input_tokens', '3': 1, '4': 1, '5': 13, '10': 'inputTokens'},
    {'1': 'output_tokens', '3': 2, '4': 1, '5': 13, '10': 'outputTokens'},
    {
      '1': 'cached_input_tokens',
      '3': 3,
      '4': 1,
      '5': 13,
      '10': 'cachedInputTokens'
    },
    {'1': 'first_token_ms', '3': 4, '4': 1, '5': 13, '10': 'firstTokenMs'},
  ],
};

/// Descriptor for `AssistantUsage`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List assistantUsageDescriptor = $convert.base64Decode(
    'Cg5Bc3Npc3RhbnRVc2FnZRIhCgxpbnB1dF90b2tlbnMYASABKA1SC2lucHV0VG9rZW5zEiMKDW'
    '91dHB1dF90b2tlbnMYAiABKA1SDG91dHB1dFRva2VucxIuChNjYWNoZWRfaW5wdXRfdG9rZW5z'
    'GAMgASgNUhFjYWNoZWRJbnB1dFRva2VucxIkCg5maXJzdF90b2tlbl9tcxgEIAEoDVIMZmlyc3'
    'RUb2tlbk1z');

@$core.Deprecated('Use generateResponseDescriptor instead')
const GenerateResponse$json = {
  '1': 'GenerateResponse',
  '2': [
    {'1': 'delta', '3': 1, '4': 1, '5': 9, '9': 0, '10': 'delta'},
    {
      '1': 'final',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AssistantReply',
      '9': 0,
      '10': 'final'
    },
    {
      '1': 'usage',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AssistantUsage',
      '9': 0,
      '10': 'usage'
    },
    {
      '1': 'error',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AssistantError',
      '9': 0,
      '10': 'error'
    },
  ],
  '8': [
    {'1': 'event'},
  ],
};

/// Descriptor for `GenerateResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List generateResponseDescriptor = $convert.base64Decode(
    'ChBHZW5lcmF0ZVJlc3BvbnNlEhYKBWRlbHRhGAEgASgJSABSBWRlbHRhEjMKBWZpbmFsGAIgAS'
    'gLMhsucXVlcmF2dWUudjEuQXNzaXN0YW50UmVwbHlIAFIFZmluYWwSMwoFdXNhZ2UYAyABKAsy'
    'Gy5xdWVyYXZ1ZS52MS5Bc3Npc3RhbnRVc2FnZUgAUgV1c2FnZRIzCgVlcnJvchgEIAEoCzIbLn'
    'F1ZXJhdnVlLnYxLkFzc2lzdGFudEVycm9ySABSBWVycm9yQgcKBWV2ZW50');
