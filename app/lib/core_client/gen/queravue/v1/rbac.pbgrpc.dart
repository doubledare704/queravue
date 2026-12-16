// This is a generated file - do not edit.
//
// Generated from queravue/v1/rbac.proto.

// @dart = 3.3

// ignore_for_file: annotate_overrides, camel_case_types, comment_references
// ignore_for_file: constant_identifier_names
// ignore_for_file: curly_braces_in_flow_control_structures
// ignore_for_file: deprecated_member_use_from_same_package, library_prefixes
// ignore_for_file: non_constant_identifier_names, prefer_relative_imports

import 'dart:async' as $async;
import 'dart:core' as $core;

import 'package:grpc/service_api.dart' as $grpc;
import 'package:protobuf/protobuf.dart' as $pb;

import 'rbac.pb.dart' as $0;

export 'rbac.pb.dart';

/// RbacService lists, previews and changes users, roles and grants (ADR 0043).
/// It needs the "user_manager" capability on the session's engine; without it
/// every call returns RBAC_ERROR_KIND_UNSUPPORTED. Changes are structured
/// (RbacChange): the UI never sends SQL, core builds the statements. Failures
/// the user can act on are returned in-band as RbacError. Unknown sessions are
/// NOT_FOUND. RBAC is never reachable over MCP.
@$pb.GrpcServiceName('queravue.v1.RbacService')
class RbacServiceClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  RbacServiceClient(super.channel, {super.options, super.interceptors});

  /// ListPrincipals returns users and roles, paged.
  $grpc.ResponseFuture<$0.ListPrincipalsResponse> listPrincipals(
    $0.ListPrincipalsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listPrincipals, request, options: options);
  }

  /// DescribePrincipal returns one principal's attributes and memberships.
  $grpc.ResponseFuture<$0.DescribePrincipalResponse> describePrincipal(
    $0.DescribePrincipalRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$describePrincipal, request, options: options);
  }

  /// ListGrants returns grants of one principal or on one object, paged.
  $grpc.ResponseFuture<$0.ListGrantsResponse> listGrants(
    $0.ListGrantsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listGrants, request, options: options);
  }

  /// PreviewChange validates a change and returns the redacted script it
  /// would run, plus warnings. Nothing is changed.
  $grpc.ResponseFuture<$0.PreviewChangeResponse> previewChange(
    $0.PreviewChangeRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$previewChange, request, options: options);
  }

  /// ApplyChange runs a previewed change. On a production connection it needs
  /// confirmed; a self-lockout needs confirmed_self_lockout.
  $grpc.ResponseFuture<$0.ApplyChangeResponse> applyChange(
    $0.ApplyChangeRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$applyChange, request, options: options);
  }

  // method descriptors

  static final _$listPrincipals =
      $grpc.ClientMethod<$0.ListPrincipalsRequest, $0.ListPrincipalsResponse>(
          '/queravue.v1.RbacService/ListPrincipals',
          ($0.ListPrincipalsRequest value) => value.writeToBuffer(),
          $0.ListPrincipalsResponse.fromBuffer);
  static final _$describePrincipal = $grpc.ClientMethod<
          $0.DescribePrincipalRequest, $0.DescribePrincipalResponse>(
      '/queravue.v1.RbacService/DescribePrincipal',
      ($0.DescribePrincipalRequest value) => value.writeToBuffer(),
      $0.DescribePrincipalResponse.fromBuffer);
  static final _$listGrants =
      $grpc.ClientMethod<$0.ListGrantsRequest, $0.ListGrantsResponse>(
          '/queravue.v1.RbacService/ListGrants',
          ($0.ListGrantsRequest value) => value.writeToBuffer(),
          $0.ListGrantsResponse.fromBuffer);
  static final _$previewChange =
      $grpc.ClientMethod<$0.PreviewChangeRequest, $0.PreviewChangeResponse>(
          '/queravue.v1.RbacService/PreviewChange',
          ($0.PreviewChangeRequest value) => value.writeToBuffer(),
          $0.PreviewChangeResponse.fromBuffer);
  static final _$applyChange =
      $grpc.ClientMethod<$0.ApplyChangeRequest, $0.ApplyChangeResponse>(
          '/queravue.v1.RbacService/ApplyChange',
          ($0.ApplyChangeRequest value) => value.writeToBuffer(),
          $0.ApplyChangeResponse.fromBuffer);
}

@$pb.GrpcServiceName('queravue.v1.RbacService')
abstract class RbacServiceBase extends $grpc.Service {
  $core.String get $name => 'queravue.v1.RbacService';

  RbacServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.ListPrincipalsRequest,
            $0.ListPrincipalsResponse>(
        'ListPrincipals',
        listPrincipals_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.ListPrincipalsRequest.fromBuffer(value),
        ($0.ListPrincipalsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.DescribePrincipalRequest,
            $0.DescribePrincipalResponse>(
        'DescribePrincipal',
        describePrincipal_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.DescribePrincipalRequest.fromBuffer(value),
        ($0.DescribePrincipalResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ListGrantsRequest, $0.ListGrantsResponse>(
        'ListGrants',
        listGrants_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.ListGrantsRequest.fromBuffer(value),
        ($0.ListGrantsResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.PreviewChangeRequest, $0.PreviewChangeResponse>(
            'PreviewChange',
            previewChange_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.PreviewChangeRequest.fromBuffer(value),
            ($0.PreviewChangeResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.ApplyChangeRequest, $0.ApplyChangeResponse>(
            'ApplyChange',
            applyChange_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.ApplyChangeRequest.fromBuffer(value),
            ($0.ApplyChangeResponse value) => value.writeToBuffer()));
  }

  $async.Future<$0.ListPrincipalsResponse> listPrincipals_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.ListPrincipalsRequest> $request) async {
    return listPrincipals($call, await $request);
  }

  $async.Future<$0.ListPrincipalsResponse> listPrincipals(
      $grpc.ServiceCall call, $0.ListPrincipalsRequest request);

  $async.Future<$0.DescribePrincipalResponse> describePrincipal_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.DescribePrincipalRequest> $request) async {
    return describePrincipal($call, await $request);
  }

  $async.Future<$0.DescribePrincipalResponse> describePrincipal(
      $grpc.ServiceCall call, $0.DescribePrincipalRequest request);

  $async.Future<$0.ListGrantsResponse> listGrants_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ListGrantsRequest> $request) async {
    return listGrants($call, await $request);
  }

  $async.Future<$0.ListGrantsResponse> listGrants(
      $grpc.ServiceCall call, $0.ListGrantsRequest request);

  $async.Future<$0.PreviewChangeResponse> previewChange_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.PreviewChangeRequest> $request) async {
    return previewChange($call, await $request);
  }

  $async.Future<$0.PreviewChangeResponse> previewChange(
      $grpc.ServiceCall call, $0.PreviewChangeRequest request);

  $async.Future<$0.ApplyChangeResponse> applyChange_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ApplyChangeRequest> $request) async {
    return applyChange($call, await $request);
  }

  $async.Future<$0.ApplyChangeResponse> applyChange(
      $grpc.ServiceCall call, $0.ApplyChangeRequest request);
}
