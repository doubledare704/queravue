// This is a generated file - do not edit.
//
// Generated from queravue/v1/agent.proto.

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

import 'agent.pb.dart' as $0;

export 'agent.pb.dart';

/// AgentService reports on and stops the core when it runs as the background
/// agent (ADR 0028, 0033).
@$pb.GrpcServiceName('queravue.v1.AgentService')
class AgentServiceClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  AgentServiceClient(super.channel, {super.options, super.interceptors});

  /// GetAgentStatus describes this core process.
  $grpc.ResponseFuture<$0.GetAgentStatusResponse> getAgentStatus(
    $0.GetAgentStatusRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getAgentStatus, request, options: options);
  }

  /// StopAgent stops the core. With drain, running jobs finish first.
  $grpc.ResponseFuture<$0.StopAgentResponse> stopAgent(
    $0.StopAgentRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$stopAgent, request, options: options);
  }

  // method descriptors

  static final _$getAgentStatus =
      $grpc.ClientMethod<$0.GetAgentStatusRequest, $0.GetAgentStatusResponse>(
          '/queravue.v1.AgentService/GetAgentStatus',
          ($0.GetAgentStatusRequest value) => value.writeToBuffer(),
          $0.GetAgentStatusResponse.fromBuffer);
  static final _$stopAgent =
      $grpc.ClientMethod<$0.StopAgentRequest, $0.StopAgentResponse>(
          '/queravue.v1.AgentService/StopAgent',
          ($0.StopAgentRequest value) => value.writeToBuffer(),
          $0.StopAgentResponse.fromBuffer);
}

@$pb.GrpcServiceName('queravue.v1.AgentService')
abstract class AgentServiceBase extends $grpc.Service {
  $core.String get $name => 'queravue.v1.AgentService';

  AgentServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.GetAgentStatusRequest,
            $0.GetAgentStatusResponse>(
        'GetAgentStatus',
        getAgentStatus_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetAgentStatusRequest.fromBuffer(value),
        ($0.GetAgentStatusResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.StopAgentRequest, $0.StopAgentResponse>(
        'StopAgent',
        stopAgent_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.StopAgentRequest.fromBuffer(value),
        ($0.StopAgentResponse value) => value.writeToBuffer()));
  }

  $async.Future<$0.GetAgentStatusResponse> getAgentStatus_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetAgentStatusRequest> $request) async {
    return getAgentStatus($call, await $request);
  }

  $async.Future<$0.GetAgentStatusResponse> getAgentStatus(
      $grpc.ServiceCall call, $0.GetAgentStatusRequest request);

  $async.Future<$0.StopAgentResponse> stopAgent_Pre($grpc.ServiceCall $call,
      $async.Future<$0.StopAgentRequest> $request) async {
    return stopAgent($call, await $request);
  }

  $async.Future<$0.StopAgentResponse> stopAgent(
      $grpc.ServiceCall call, $0.StopAgentRequest request);
}
