// This is a generated file - do not edit.
//
// Generated from queravue/v1/rbac.proto.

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

@$core.Deprecated('Use rbacErrorKindDescriptor instead')
const RbacErrorKind$json = {
  '1': 'RbacErrorKind',
  '2': [
    {'1': 'RBAC_ERROR_KIND_UNSPECIFIED', '2': 0},
    {'1': 'RBAC_ERROR_KIND_UNSUPPORTED', '2': 1},
    {'1': 'RBAC_ERROR_KIND_PERMISSION_DENIED', '2': 2},
    {'1': 'RBAC_ERROR_KIND_PREVIEW_STALE', '2': 3},
    {'1': 'RBAC_ERROR_KIND_CONFIRMATION_REQUIRED', '2': 4},
    {'1': 'RBAC_ERROR_KIND_SELF_LOCKOUT_CONFIRMATION_REQUIRED', '2': 5},
    {'1': 'RBAC_ERROR_KIND_BUILT_IN', '2': 6},
  ],
};

/// Descriptor for `RbacErrorKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List rbacErrorKindDescriptor = $convert.base64Decode(
    'Cg1SYmFjRXJyb3JLaW5kEh8KG1JCQUNfRVJST1JfS0lORF9VTlNQRUNJRklFRBAAEh8KG1JCQU'
    'NfRVJST1JfS0lORF9VTlNVUFBPUlRFRBABEiUKIVJCQUNfRVJST1JfS0lORF9QRVJNSVNTSU9O'
    'X0RFTklFRBACEiEKHVJCQUNfRVJST1JfS0lORF9QUkVWSUVXX1NUQUxFEAMSKQolUkJBQ19FUl'
    'JPUl9LSU5EX0NPTkZJUk1BVElPTl9SRVFVSVJFRBAEEjYKMlJCQUNfRVJST1JfS0lORF9TRUxG'
    'X0xPQ0tPVVRfQ09ORklSTUFUSU9OX1JFUVVJUkVEEAUSHAoYUkJBQ19FUlJPUl9LSU5EX0JVSU'
    'xUX0lOEAY=');

@$core.Deprecated('Use principalKindDescriptor instead')
const PrincipalKind$json = {
  '1': 'PrincipalKind',
  '2': [
    {'1': 'PRINCIPAL_KIND_UNSPECIFIED', '2': 0},
    {'1': 'PRINCIPAL_KIND_USER', '2': 1},
    {'1': 'PRINCIPAL_KIND_ROLE', '2': 2},
  ],
};

/// Descriptor for `PrincipalKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List principalKindDescriptor = $convert.base64Decode(
    'Cg1QcmluY2lwYWxLaW5kEh4KGlBSSU5DSVBBTF9LSU5EX1VOU1BFQ0lGSUVEEAASFwoTUFJJTk'
    'NJUEFMX0tJTkRfVVNFUhABEhcKE1BSSU5DSVBBTF9LSU5EX1JPTEUQAg==');

@$core.Deprecated('Use grantObjectKindDescriptor instead')
const GrantObjectKind$json = {
  '1': 'GrantObjectKind',
  '2': [
    {'1': 'GRANT_OBJECT_KIND_UNSPECIFIED', '2': 0},
    {'1': 'GRANT_OBJECT_KIND_GLOBAL', '2': 1},
    {'1': 'GRANT_OBJECT_KIND_DATABASE', '2': 2},
    {'1': 'GRANT_OBJECT_KIND_SCHEMA', '2': 3},
    {'1': 'GRANT_OBJECT_KIND_TABLE', '2': 4},
    {'1': 'GRANT_OBJECT_KIND_COLUMN', '2': 5},
    {'1': 'GRANT_OBJECT_KIND_ROUTINE', '2': 6},
    {'1': 'GRANT_OBJECT_KIND_SEQUENCE', '2': 7},
    {'1': 'GRANT_OBJECT_KIND_COLLECTION', '2': 8},
  ],
};

/// Descriptor for `GrantObjectKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List grantObjectKindDescriptor = $convert.base64Decode(
    'Cg9HcmFudE9iamVjdEtpbmQSIQodR1JBTlRfT0JKRUNUX0tJTkRfVU5TUEVDSUZJRUQQABIcCh'
    'hHUkFOVF9PQkpFQ1RfS0lORF9HTE9CQUwQARIeChpHUkFOVF9PQkpFQ1RfS0lORF9EQVRBQkFT'
    'RRACEhwKGEdSQU5UX09CSkVDVF9LSU5EX1NDSEVNQRADEhsKF0dSQU5UX09CSkVDVF9LSU5EX1'
    'RBQkxFEAQSHAoYR1JBTlRfT0JKRUNUX0tJTkRfQ09MVU1OEAUSHQoZR1JBTlRfT0JKRUNUX0tJ'
    'TkRfUk9VVElORRAGEh4KGkdSQU5UX09CSkVDVF9LSU5EX1NFUVVFTkNFEAcSIAocR1JBTlRfT0'
    'JKRUNUX0tJTkRfQ09MTEVDVElPThAI');

@$core.Deprecated('Use rbacWarningKindDescriptor instead')
const RbacWarningKind$json = {
  '1': 'RbacWarningKind',
  '2': [
    {'1': 'RBAC_WARNING_KIND_UNSPECIFIED', '2': 0},
    {'1': 'RBAC_WARNING_KIND_PRODUCTION', '2': 1},
    {'1': 'RBAC_WARNING_KIND_SELF_LOCKOUT', '2': 2},
    {'1': 'RBAC_WARNING_KIND_BUILT_IN', '2': 3},
  ],
};

/// Descriptor for `RbacWarningKind`. Decode as a `google.protobuf.EnumDescriptorProto`.
final $typed_data.Uint8List rbacWarningKindDescriptor = $convert.base64Decode(
    'Cg9SYmFjV2FybmluZ0tpbmQSIQodUkJBQ19XQVJOSU5HX0tJTkRfVU5TUEVDSUZJRUQQABIgCh'
    'xSQkFDX1dBUk5JTkdfS0lORF9QUk9EVUNUSU9OEAESIgoeUkJBQ19XQVJOSU5HX0tJTkRfU0VM'
    'Rl9MT0NLT1VUEAISHgoaUkJBQ19XQVJOSU5HX0tJTkRfQlVJTFRfSU4QAw==');

@$core.Deprecated('Use rbacErrorDescriptor instead')
const RbacError$json = {
  '1': 'RbacError',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.RbacErrorKind',
      '10': 'kind'
    },
    {'1': 'message', '3': 2, '4': 1, '5': 9, '10': 'message'},
    {'1': 'hint', '3': 3, '4': 1, '5': 9, '10': 'hint'},
  ],
};

/// Descriptor for `RbacError`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rbacErrorDescriptor = $convert.base64Decode(
    'CglSYmFjRXJyb3ISLgoEa2luZBgBIAEoDjIaLnF1ZXJhdnVlLnYxLlJiYWNFcnJvcktpbmRSBG'
    'tpbmQSGAoHbWVzc2FnZRgCIAEoCVIHbWVzc2FnZRISCgRoaW50GAMgASgJUgRoaW50');

@$core.Deprecated('Use principalRefDescriptor instead')
const PrincipalRef$json = {
  '1': 'PrincipalRef',
  '2': [
    {'1': 'name', '3': 1, '4': 1, '5': 9, '10': 'name'},
    {'1': 'host', '3': 2, '4': 1, '5': 9, '10': 'host'},
    {'1': 'database', '3': 3, '4': 1, '5': 9, '10': 'database'},
  ],
};

/// Descriptor for `PrincipalRef`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List principalRefDescriptor = $convert.base64Decode(
    'CgxQcmluY2lwYWxSZWYSEgoEbmFtZRgBIAEoCVIEbmFtZRISCgRob3N0GAIgASgJUgRob3N0Eh'
    'oKCGRhdGFiYXNlGAMgASgJUghkYXRhYmFzZQ==');

@$core.Deprecated('Use principalAttributeDescriptor instead')
const PrincipalAttribute$json = {
  '1': 'PrincipalAttribute',
  '2': [
    {'1': 'key', '3': 1, '4': 1, '5': 9, '10': 'key'},
    {'1': 'value', '3': 2, '4': 1, '5': 9, '10': 'value'},
  ],
};

/// Descriptor for `PrincipalAttribute`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List principalAttributeDescriptor = $convert.base64Decode(
    'ChJQcmluY2lwYWxBdHRyaWJ1dGUSEAoDa2V5GAEgASgJUgNrZXkSFAoFdmFsdWUYAiABKAlSBX'
    'ZhbHVl');

@$core.Deprecated('Use principalDescriptor instead')
const Principal$json = {
  '1': 'Principal',
  '2': [
    {
      '1': 'ref',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'ref'
    },
    {
      '1': 'kind',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.PrincipalKind',
      '10': 'kind'
    },
    {'1': 'built_in', '3': 3, '4': 1, '5': 8, '10': 'builtIn'},
    {'1': 'is_session_login', '3': 4, '4': 1, '5': 8, '10': 'isSessionLogin'},
    {
      '1': 'attributes',
      '3': 5,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.PrincipalAttribute',
      '10': 'attributes'
    },
  ],
};

/// Descriptor for `Principal`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List principalDescriptor = $convert.base64Decode(
    'CglQcmluY2lwYWwSKwoDcmVmGAEgASgLMhkucXVlcmF2dWUudjEuUHJpbmNpcGFsUmVmUgNyZW'
    'YSLgoEa2luZBgCIAEoDjIaLnF1ZXJhdnVlLnYxLlByaW5jaXBhbEtpbmRSBGtpbmQSGQoIYnVp'
    'bHRfaW4YAyABKAhSB2J1aWx0SW4SKAoQaXNfc2Vzc2lvbl9sb2dpbhgEIAEoCFIOaXNTZXNzaW'
    '9uTG9naW4SPwoKYXR0cmlidXRlcxgFIAMoCzIfLnF1ZXJhdnVlLnYxLlByaW5jaXBhbEF0dHJp'
    'YnV0ZVIKYXR0cmlidXRlcw==');

@$core.Deprecated('Use membershipDescriptor instead')
const Membership$json = {
  '1': 'Membership',
  '2': [
    {
      '1': 'role',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'role'
    },
    {'1': 'admin_option', '3': 2, '4': 1, '5': 8, '10': 'adminOption'},
    {'1': 'inherit', '3': 3, '4': 1, '5': 8, '10': 'inherit'},
  ],
};

/// Descriptor for `Membership`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List membershipDescriptor = $convert.base64Decode(
    'CgpNZW1iZXJzaGlwEi0KBHJvbGUYASABKAsyGS5xdWVyYXZ1ZS52MS5QcmluY2lwYWxSZWZSBH'
    'JvbGUSIQoMYWRtaW5fb3B0aW9uGAIgASgIUgthZG1pbk9wdGlvbhIYCgdpbmhlcml0GAMgASgI'
    'Ugdpbmhlcml0');

@$core.Deprecated('Use grantObjectDescriptor instead')
const GrantObject$json = {
  '1': 'GrantObject',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.GrantObjectKind',
      '10': 'kind'
    },
    {'1': 'path', '3': 2, '4': 3, '5': 9, '10': 'path'},
  ],
};

/// Descriptor for `GrantObject`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List grantObjectDescriptor = $convert.base64Decode(
    'CgtHcmFudE9iamVjdBIwCgRraW5kGAEgASgOMhwucXVlcmF2dWUudjEuR3JhbnRPYmplY3RLaW'
    '5kUgRraW5kEhIKBHBhdGgYAiADKAlSBHBhdGg=');

@$core.Deprecated('Use grantDescriptor instead')
const Grant$json = {
  '1': 'Grant',
  '2': [
    {
      '1': 'grantee',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'grantee'
    },
    {
      '1': 'object',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.GrantObject',
      '10': 'object'
    },
    {'1': 'privileges', '3': 3, '4': 3, '5': 9, '10': 'privileges'},
    {'1': 'grant_option', '3': 4, '4': 1, '5': 8, '10': 'grantOption'},
    {
      '1': 'inherited_from',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'inheritedFrom'
    },
  ],
};

/// Descriptor for `Grant`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List grantDescriptor = $convert.base64Decode(
    'CgVHcmFudBIzCgdncmFudGVlGAEgASgLMhkucXVlcmF2dWUudjEuUHJpbmNpcGFsUmVmUgdncm'
    'FudGVlEjAKBm9iamVjdBgCIAEoCzIYLnF1ZXJhdnVlLnYxLkdyYW50T2JqZWN0UgZvYmplY3QS'
    'HgoKcHJpdmlsZWdlcxgDIAMoCVIKcHJpdmlsZWdlcxIhCgxncmFudF9vcHRpb24YBCABKAhSC2'
    'dyYW50T3B0aW9uEkAKDmluaGVyaXRlZF9mcm9tGAUgASgLMhkucXVlcmF2dWUudjEuUHJpbmNp'
    'cGFsUmVmUg1pbmhlcml0ZWRGcm9t');

@$core.Deprecated('Use listPrincipalsRequestDescriptor instead')
const ListPrincipalsRequest$json = {
  '1': 'ListPrincipalsRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
    {'1': 'search', '3': 2, '4': 1, '5': 9, '10': 'search'},
    {'1': 'page_size', '3': 3, '4': 1, '5': 13, '10': 'pageSize'},
    {'1': 'page_token', '3': 4, '4': 1, '5': 9, '10': 'pageToken'},
  ],
};

/// Descriptor for `ListPrincipalsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listPrincipalsRequestDescriptor = $convert.base64Decode(
    'ChVMaXN0UHJpbmNpcGFsc1JlcXVlc3QSHQoKc2Vzc2lvbl9pZBgBIAEoCVIJc2Vzc2lvbklkEh'
    'YKBnNlYXJjaBgCIAEoCVIGc2VhcmNoEhsKCXBhZ2Vfc2l6ZRgDIAEoDVIIcGFnZVNpemUSHQoK'
    'cGFnZV90b2tlbhgEIAEoCVIJcGFnZVRva2Vu');

@$core.Deprecated('Use listPrincipalsResponseDescriptor instead')
const ListPrincipalsResponse$json = {
  '1': 'ListPrincipalsResponse',
  '2': [
    {
      '1': 'principals',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Principal',
      '10': 'principals'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RbacError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `ListPrincipalsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listPrincipalsResponseDescriptor = $convert.base64Decode(
    'ChZMaXN0UHJpbmNpcGFsc1Jlc3BvbnNlEjYKCnByaW5jaXBhbHMYASADKAsyFi5xdWVyYXZ1ZS'
    '52MS5QcmluY2lwYWxSCnByaW5jaXBhbHMSJgoPbmV4dF9wYWdlX3Rva2VuGAIgASgJUg1uZXh0'
    'UGFnZVRva2VuEiwKBWVycm9yGAMgASgLMhYucXVlcmF2dWUudjEuUmJhY0Vycm9yUgVlcnJvcg'
    '==');

@$core.Deprecated('Use describePrincipalRequestDescriptor instead')
const DescribePrincipalRequest$json = {
  '1': 'DescribePrincipalRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
    {
      '1': 'ref',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'ref'
    },
  ],
};

/// Descriptor for `DescribePrincipalRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List describePrincipalRequestDescriptor =
    $convert.base64Decode(
        'ChhEZXNjcmliZVByaW5jaXBhbFJlcXVlc3QSHQoKc2Vzc2lvbl9pZBgBIAEoCVIJc2Vzc2lvbk'
        'lkEisKA3JlZhgCIAEoCzIZLnF1ZXJhdnVlLnYxLlByaW5jaXBhbFJlZlIDcmVm');

@$core.Deprecated('Use describePrincipalResponseDescriptor instead')
const DescribePrincipalResponse$json = {
  '1': 'DescribePrincipalResponse',
  '2': [
    {
      '1': 'principal',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.Principal',
      '10': 'principal'
    },
    {
      '1': 'memberships',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Membership',
      '10': 'memberships'
    },
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RbacError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `DescribePrincipalResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List describePrincipalResponseDescriptor = $convert.base64Decode(
    'ChlEZXNjcmliZVByaW5jaXBhbFJlc3BvbnNlEjQKCXByaW5jaXBhbBgBIAEoCzIWLnF1ZXJhdn'
    'VlLnYxLlByaW5jaXBhbFIJcHJpbmNpcGFsEjkKC21lbWJlcnNoaXBzGAIgAygLMhcucXVlcmF2'
    'dWUudjEuTWVtYmVyc2hpcFILbWVtYmVyc2hpcHMSLAoFZXJyb3IYAyABKAsyFi5xdWVyYXZ1ZS'
    '52MS5SYmFjRXJyb3JSBWVycm9y');

@$core.Deprecated('Use listGrantsRequestDescriptor instead')
const ListGrantsRequest$json = {
  '1': 'ListGrantsRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
    {
      '1': 'principal',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '9': 0,
      '10': 'principal'
    },
    {
      '1': 'object',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.GrantObject',
      '9': 0,
      '10': 'object'
    },
    {'1': 'page_size', '3': 4, '4': 1, '5': 13, '10': 'pageSize'},
    {'1': 'page_token', '3': 5, '4': 1, '5': 9, '10': 'pageToken'},
  ],
  '8': [
    {'1': 'scope'},
  ],
};

/// Descriptor for `ListGrantsRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listGrantsRequestDescriptor = $convert.base64Decode(
    'ChFMaXN0R3JhbnRzUmVxdWVzdBIdCgpzZXNzaW9uX2lkGAEgASgJUglzZXNzaW9uSWQSOQoJcH'
    'JpbmNpcGFsGAIgASgLMhkucXVlcmF2dWUudjEuUHJpbmNpcGFsUmVmSABSCXByaW5jaXBhbBIy'
    'CgZvYmplY3QYAyABKAsyGC5xdWVyYXZ1ZS52MS5HcmFudE9iamVjdEgAUgZvYmplY3QSGwoJcG'
    'FnZV9zaXplGAQgASgNUghwYWdlU2l6ZRIdCgpwYWdlX3Rva2VuGAUgASgJUglwYWdlVG9rZW5C'
    'BwoFc2NvcGU=');

@$core.Deprecated('Use listGrantsResponseDescriptor instead')
const ListGrantsResponse$json = {
  '1': 'ListGrantsResponse',
  '2': [
    {
      '1': 'grants',
      '3': 1,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.Grant',
      '10': 'grants'
    },
    {'1': 'next_page_token', '3': 2, '4': 1, '5': 9, '10': 'nextPageToken'},
    {
      '1': 'error',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RbacError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `ListGrantsResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List listGrantsResponseDescriptor = $convert.base64Decode(
    'ChJMaXN0R3JhbnRzUmVzcG9uc2USKgoGZ3JhbnRzGAEgAygLMhIucXVlcmF2dWUudjEuR3Jhbn'
    'RSBmdyYW50cxImCg9uZXh0X3BhZ2VfdG9rZW4YAiABKAlSDW5leHRQYWdlVG9rZW4SLAoFZXJy'
    'b3IYAyABKAsyFi5xdWVyYXZ1ZS52MS5SYmFjRXJyb3JSBWVycm9y');

@$core.Deprecated('Use createPrincipalDescriptor instead')
const CreatePrincipal$json = {
  '1': 'CreatePrincipal',
  '2': [
    {
      '1': 'ref',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'ref'
    },
    {
      '1': 'kind',
      '3': 2,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.PrincipalKind',
      '10': 'kind'
    },
    {
      '1': 'attributes',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.PrincipalAttribute',
      '10': 'attributes'
    },
    {'1': 'password', '3': 4, '4': 1, '5': 9, '10': 'password'},
  ],
};

/// Descriptor for `CreatePrincipal`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List createPrincipalDescriptor = $convert.base64Decode(
    'Cg9DcmVhdGVQcmluY2lwYWwSKwoDcmVmGAEgASgLMhkucXVlcmF2dWUudjEuUHJpbmNpcGFsUm'
    'VmUgNyZWYSLgoEa2luZBgCIAEoDjIaLnF1ZXJhdnVlLnYxLlByaW5jaXBhbEtpbmRSBGtpbmQS'
    'PwoKYXR0cmlidXRlcxgDIAMoCzIfLnF1ZXJhdnVlLnYxLlByaW5jaXBhbEF0dHJpYnV0ZVIKYX'
    'R0cmlidXRlcxIaCghwYXNzd29yZBgEIAEoCVIIcGFzc3dvcmQ=');

@$core.Deprecated('Use alterPrincipalDescriptor instead')
const AlterPrincipal$json = {
  '1': 'AlterPrincipal',
  '2': [
    {
      '1': 'ref',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'ref'
    },
    {
      '1': 'attributes',
      '3': 2,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.PrincipalAttribute',
      '10': 'attributes'
    },
  ],
};

/// Descriptor for `AlterPrincipal`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List alterPrincipalDescriptor = $convert.base64Decode(
    'Cg5BbHRlclByaW5jaXBhbBIrCgNyZWYYASABKAsyGS5xdWVyYXZ1ZS52MS5QcmluY2lwYWxSZW'
    'ZSA3JlZhI/CgphdHRyaWJ1dGVzGAIgAygLMh8ucXVlcmF2dWUudjEuUHJpbmNpcGFsQXR0cmli'
    'dXRlUgphdHRyaWJ1dGVz');

@$core.Deprecated('Use dropPrincipalDescriptor instead')
const DropPrincipal$json = {
  '1': 'DropPrincipal',
  '2': [
    {
      '1': 'ref',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'ref'
    },
  ],
};

/// Descriptor for `DropPrincipal`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List dropPrincipalDescriptor = $convert.base64Decode(
    'Cg1Ecm9wUHJpbmNpcGFsEisKA3JlZhgBIAEoCzIZLnF1ZXJhdnVlLnYxLlByaW5jaXBhbFJlZl'
    'IDcmVm');

@$core.Deprecated('Use grantPrivilegesDescriptor instead')
const GrantPrivileges$json = {
  '1': 'GrantPrivileges',
  '2': [
    {
      '1': 'grantee',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'grantee'
    },
    {
      '1': 'object',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.GrantObject',
      '10': 'object'
    },
    {'1': 'privileges', '3': 3, '4': 3, '5': 9, '10': 'privileges'},
    {'1': 'grant_option', '3': 4, '4': 1, '5': 8, '10': 'grantOption'},
  ],
};

/// Descriptor for `GrantPrivileges`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List grantPrivilegesDescriptor = $convert.base64Decode(
    'Cg9HcmFudFByaXZpbGVnZXMSMwoHZ3JhbnRlZRgBIAEoCzIZLnF1ZXJhdnVlLnYxLlByaW5jaX'
    'BhbFJlZlIHZ3JhbnRlZRIwCgZvYmplY3QYAiABKAsyGC5xdWVyYXZ1ZS52MS5HcmFudE9iamVj'
    'dFIGb2JqZWN0Eh4KCnByaXZpbGVnZXMYAyADKAlSCnByaXZpbGVnZXMSIQoMZ3JhbnRfb3B0aW'
    '9uGAQgASgIUgtncmFudE9wdGlvbg==');

@$core.Deprecated('Use revokePrivilegesDescriptor instead')
const RevokePrivileges$json = {
  '1': 'RevokePrivileges',
  '2': [
    {
      '1': 'grantee',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'grantee'
    },
    {
      '1': 'object',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.GrantObject',
      '10': 'object'
    },
    {'1': 'privileges', '3': 3, '4': 3, '5': 9, '10': 'privileges'},
  ],
};

/// Descriptor for `RevokePrivileges`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List revokePrivilegesDescriptor = $convert.base64Decode(
    'ChBSZXZva2VQcml2aWxlZ2VzEjMKB2dyYW50ZWUYASABKAsyGS5xdWVyYXZ1ZS52MS5QcmluY2'
    'lwYWxSZWZSB2dyYW50ZWUSMAoGb2JqZWN0GAIgASgLMhgucXVlcmF2dWUudjEuR3JhbnRPYmpl'
    'Y3RSBm9iamVjdBIeCgpwcml2aWxlZ2VzGAMgAygJUgpwcml2aWxlZ2Vz');

@$core.Deprecated('Use setMembershipDescriptor instead')
const SetMembership$json = {
  '1': 'SetMembership',
  '2': [
    {
      '1': 'member',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'member'
    },
    {
      '1': 'role',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'role'
    },
    {'1': 'granted', '3': 3, '4': 1, '5': 8, '10': 'granted'},
    {'1': 'admin_option', '3': 4, '4': 1, '5': 8, '10': 'adminOption'},
  ],
};

/// Descriptor for `SetMembership`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setMembershipDescriptor = $convert.base64Decode(
    'Cg1TZXRNZW1iZXJzaGlwEjEKBm1lbWJlchgBIAEoCzIZLnF1ZXJhdnVlLnYxLlByaW5jaXBhbF'
    'JlZlIGbWVtYmVyEi0KBHJvbGUYAiABKAsyGS5xdWVyYXZ1ZS52MS5QcmluY2lwYWxSZWZSBHJv'
    'bGUSGAoHZ3JhbnRlZBgDIAEoCFIHZ3JhbnRlZBIhCgxhZG1pbl9vcHRpb24YBCABKAhSC2FkbW'
    'luT3B0aW9u');

@$core.Deprecated('Use setPasswordDescriptor instead')
const SetPassword$json = {
  '1': 'SetPassword',
  '2': [
    {
      '1': 'ref',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.PrincipalRef',
      '10': 'ref'
    },
    {'1': 'password', '3': 2, '4': 1, '5': 9, '10': 'password'},
  ],
};

/// Descriptor for `SetPassword`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List setPasswordDescriptor = $convert.base64Decode(
    'CgtTZXRQYXNzd29yZBIrCgNyZWYYASABKAsyGS5xdWVyYXZ1ZS52MS5QcmluY2lwYWxSZWZSA3'
    'JlZhIaCghwYXNzd29yZBgCIAEoCVIIcGFzc3dvcmQ=');

@$core.Deprecated('Use rbacChangeDescriptor instead')
const RbacChange$json = {
  '1': 'RbacChange',
  '2': [
    {
      '1': 'create_principal',
      '3': 1,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.CreatePrincipal',
      '9': 0,
      '10': 'createPrincipal'
    },
    {
      '1': 'alter_principal',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.AlterPrincipal',
      '9': 0,
      '10': 'alterPrincipal'
    },
    {
      '1': 'drop_principal',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.DropPrincipal',
      '9': 0,
      '10': 'dropPrincipal'
    },
    {
      '1': 'grant',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.GrantPrivileges',
      '9': 0,
      '10': 'grant'
    },
    {
      '1': 'revoke',
      '3': 5,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RevokePrivileges',
      '9': 0,
      '10': 'revoke'
    },
    {
      '1': 'set_membership',
      '3': 6,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.SetMembership',
      '9': 0,
      '10': 'setMembership'
    },
    {
      '1': 'set_password',
      '3': 7,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.SetPassword',
      '9': 0,
      '10': 'setPassword'
    },
  ],
  '8': [
    {'1': 'operation'},
  ],
};

/// Descriptor for `RbacChange`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rbacChangeDescriptor = $convert.base64Decode(
    'CgpSYmFjQ2hhbmdlEkkKEGNyZWF0ZV9wcmluY2lwYWwYASABKAsyHC5xdWVyYXZ1ZS52MS5Dcm'
    'VhdGVQcmluY2lwYWxIAFIPY3JlYXRlUHJpbmNpcGFsEkYKD2FsdGVyX3ByaW5jaXBhbBgCIAEo'
    'CzIbLnF1ZXJhdnVlLnYxLkFsdGVyUHJpbmNpcGFsSABSDmFsdGVyUHJpbmNpcGFsEkMKDmRyb3'
    'BfcHJpbmNpcGFsGAMgASgLMhoucXVlcmF2dWUudjEuRHJvcFByaW5jaXBhbEgAUg1kcm9wUHJp'
    'bmNpcGFsEjQKBWdyYW50GAQgASgLMhwucXVlcmF2dWUudjEuR3JhbnRQcml2aWxlZ2VzSABSBW'
    'dyYW50EjcKBnJldm9rZRgFIAEoCzIdLnF1ZXJhdnVlLnYxLlJldm9rZVByaXZpbGVnZXNIAFIG'
    'cmV2b2tlEkMKDnNldF9tZW1iZXJzaGlwGAYgASgLMhoucXVlcmF2dWUudjEuU2V0TWVtYmVyc2'
    'hpcEgAUg1zZXRNZW1iZXJzaGlwEj0KDHNldF9wYXNzd29yZBgHIAEoCzIYLnF1ZXJhdnVlLnYx'
    'LlNldFBhc3N3b3JkSABSC3NldFBhc3N3b3JkQgsKCW9wZXJhdGlvbg==');

@$core.Deprecated('Use rbacWarningDescriptor instead')
const RbacWarning$json = {
  '1': 'RbacWarning',
  '2': [
    {
      '1': 'kind',
      '3': 1,
      '4': 1,
      '5': 14,
      '6': '.queravue.v1.RbacWarningKind',
      '10': 'kind'
    },
    {'1': 'message', '3': 2, '4': 1, '5': 9, '10': 'message'},
  ],
};

/// Descriptor for `RbacWarning`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List rbacWarningDescriptor = $convert.base64Decode(
    'CgtSYmFjV2FybmluZxIwCgRraW5kGAEgASgOMhwucXVlcmF2dWUudjEuUmJhY1dhcm5pbmdLaW'
    '5kUgRraW5kEhgKB21lc3NhZ2UYAiABKAlSB21lc3NhZ2U=');

@$core.Deprecated('Use previewChangeRequestDescriptor instead')
const PreviewChangeRequest$json = {
  '1': 'PreviewChangeRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
    {
      '1': 'change',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RbacChange',
      '10': 'change'
    },
  ],
};

/// Descriptor for `PreviewChangeRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List previewChangeRequestDescriptor = $convert.base64Decode(
    'ChRQcmV2aWV3Q2hhbmdlUmVxdWVzdBIdCgpzZXNzaW9uX2lkGAEgASgJUglzZXNzaW9uSWQSLw'
    'oGY2hhbmdlGAIgASgLMhcucXVlcmF2dWUudjEuUmJhY0NoYW5nZVIGY2hhbmdl');

@$core.Deprecated('Use previewChangeResponseDescriptor instead')
const PreviewChangeResponse$json = {
  '1': 'PreviewChangeResponse',
  '2': [
    {'1': 'preview_token', '3': 1, '4': 1, '5': 9, '10': 'previewToken'},
    {'1': 'script', '3': 2, '4': 1, '5': 9, '10': 'script'},
    {
      '1': 'warnings',
      '3': 3,
      '4': 3,
      '5': 11,
      '6': '.queravue.v1.RbacWarning',
      '10': 'warnings'
    },
    {
      '1': 'error',
      '3': 4,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RbacError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `PreviewChangeResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List previewChangeResponseDescriptor = $convert.base64Decode(
    'ChVQcmV2aWV3Q2hhbmdlUmVzcG9uc2USIwoNcHJldmlld190b2tlbhgBIAEoCVIMcHJldmlld1'
    'Rva2VuEhYKBnNjcmlwdBgCIAEoCVIGc2NyaXB0EjQKCHdhcm5pbmdzGAMgAygLMhgucXVlcmF2'
    'dWUudjEuUmJhY1dhcm5pbmdSCHdhcm5pbmdzEiwKBWVycm9yGAQgASgLMhYucXVlcmF2dWUudj'
    'EuUmJhY0Vycm9yUgVlcnJvcg==');

@$core.Deprecated('Use applyChangeRequestDescriptor instead')
const ApplyChangeRequest$json = {
  '1': 'ApplyChangeRequest',
  '2': [
    {'1': 'session_id', '3': 1, '4': 1, '5': 9, '10': 'sessionId'},
    {'1': 'preview_token', '3': 2, '4': 1, '5': 9, '10': 'previewToken'},
    {
      '1': 'change',
      '3': 3,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RbacChange',
      '10': 'change'
    },
    {'1': 'confirmed', '3': 4, '4': 1, '5': 8, '10': 'confirmed'},
    {
      '1': 'confirmed_self_lockout',
      '3': 5,
      '4': 1,
      '5': 8,
      '10': 'confirmedSelfLockout'
    },
  ],
};

/// Descriptor for `ApplyChangeRequest`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List applyChangeRequestDescriptor = $convert.base64Decode(
    'ChJBcHBseUNoYW5nZVJlcXVlc3QSHQoKc2Vzc2lvbl9pZBgBIAEoCVIJc2Vzc2lvbklkEiMKDX'
    'ByZXZpZXdfdG9rZW4YAiABKAlSDHByZXZpZXdUb2tlbhIvCgZjaGFuZ2UYAyABKAsyFy5xdWVy'
    'YXZ1ZS52MS5SYmFjQ2hhbmdlUgZjaGFuZ2USHAoJY29uZmlybWVkGAQgASgIUgljb25maXJtZW'
    'QSNAoWY29uZmlybWVkX3NlbGZfbG9ja291dBgFIAEoCFIUY29uZmlybWVkU2VsZkxvY2tvdXQ=');

@$core.Deprecated('Use applyChangeResponseDescriptor instead')
const ApplyChangeResponse$json = {
  '1': 'ApplyChangeResponse',
  '2': [
    {'1': 'script', '3': 1, '4': 1, '5': 9, '10': 'script'},
    {
      '1': 'error',
      '3': 2,
      '4': 1,
      '5': 11,
      '6': '.queravue.v1.RbacError',
      '10': 'error'
    },
  ],
};

/// Descriptor for `ApplyChangeResponse`. Decode as a `google.protobuf.DescriptorProto`.
final $typed_data.Uint8List applyChangeResponseDescriptor = $convert.base64Decode(
    'ChNBcHBseUNoYW5nZVJlc3BvbnNlEhYKBnNjcmlwdBgBIAEoCVIGc2NyaXB0EiwKBWVycm9yGA'
    'IgASgLMhYucXVlcmF2dWUudjEuUmJhY0Vycm9yUgVlcnJvcg==');
