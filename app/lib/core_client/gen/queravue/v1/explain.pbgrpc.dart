// This is a generated file - do not edit.
//
// Generated from queravue/v1/explain.proto.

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

import 'explain.pb.dart' as $0;

export 'explain.pb.dart';

/// ExplainService returns query plans as one normalised tree for every engine
/// (ADR 0026). The UI offers it only when the connection reports the "explain"
/// capability. Failures the user can act on are returned in-band as
/// ExplainError. Unknown sessions are NOT_FOUND and sessions without the
/// capability are FAILED_PRECONDITION.
@$pb.GrpcServiceName('queravue.v1.ExplainService')
class ExplainServiceClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  ExplainServiceClient(super.channel, {super.options, super.interceptors});

  /// GetExplainOptions reports which modes the session's engine supports.
  $grpc.ResponseFuture<$0.GetExplainOptionsResponse> getExplainOptions(
    $0.GetExplainOptionsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getExplainOptions, request, options: options);
  }

  /// Explain plans, or in ANALYZE mode runs, one statement and returns its plan.
  /// ANALYZE runs on the session's statement slot; QueryService.Cancel or
  /// cancelling the call stops it.
  $grpc.ResponseFuture<$0.ExplainResponse> explain(
    $0.ExplainRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$explain, request, options: options);
  }

  // method descriptors

  static final _$getExplainOptions = $grpc.ClientMethod<
          $0.GetExplainOptionsRequest, $0.GetExplainOptionsResponse>(
      '/queravue.v1.ExplainService/GetExplainOptions',
      ($0.GetExplainOptionsRequest value) => value.writeToBuffer(),
      $0.GetExplainOptionsResponse.fromBuffer);
  static final _$explain =
      $grpc.ClientMethod<$0.ExplainRequest, $0.ExplainResponse>(
          '/queravue.v1.ExplainService/Explain',
          ($0.ExplainRequest value) => value.writeToBuffer(),
          $0.ExplainResponse.fromBuffer);
}

@$pb.GrpcServiceName('queravue.v1.ExplainService')
abstract class ExplainServiceBase extends $grpc.Service {
  $core.String get $name => 'queravue.v1.ExplainService';

  ExplainServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.GetExplainOptionsRequest,
            $0.GetExplainOptionsResponse>(
        'GetExplainOptions',
        getExplainOptions_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetExplainOptionsRequest.fromBuffer(value),
        ($0.GetExplainOptionsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ExplainRequest, $0.ExplainResponse>(
        'Explain',
        explain_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.ExplainRequest.fromBuffer(value),
        ($0.ExplainResponse value) => value.writeToBuffer()));
  }

  $async.Future<$0.GetExplainOptionsResponse> getExplainOptions_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetExplainOptionsRequest> $request) async {
    return getExplainOptions($call, await $request);
  }

  $async.Future<$0.GetExplainOptionsResponse> getExplainOptions(
      $grpc.ServiceCall call, $0.GetExplainOptionsRequest request);

  $async.Future<$0.ExplainResponse> explain_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ExplainRequest> $request) async {
    return explain($call, await $request);
  }

  $async.Future<$0.ExplainResponse> explain(
      $grpc.ServiceCall call, $0.ExplainRequest request);
}
