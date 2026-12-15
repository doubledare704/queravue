// This is a generated file - do not edit.
//
// Generated from queravue/v1/mcp.proto.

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

import 'mcp.pb.dart' as $0;

export 'mcp.pb.dart';

/// McpService hosts the MCP server inside core (ADR 0041, 0042). The
/// `queravued mcp` bridge pipes a client's JSON-RPC over Session; the app
/// approves writes over WatchApprovals and DecideApproval. Offered when Hello
/// lists mcp.
@$pb.GrpcServiceName('queravue.v1.McpService')
class McpServiceClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  McpServiceClient(super.channel, {super.options, super.interceptors});

  /// Session carries one MCP session: each frame is one JSON-RPC message, in
  /// either direction. Closing the stream ends the session and cancels its
  /// in-flight calls.
  $grpc.ResponseStream<$0.SessionResponse> session(
    $async.Stream<$0.SessionRequest> request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(_$session, request, options: options);
  }

  /// WatchApprovals streams pending write approvals and their resolution to
  /// the app. While no watcher is attached, execute fails with NO_APPROVER.
  $grpc.ResponseStream<$0.WatchApprovalsResponse> watchApprovals(
    $0.WatchApprovalsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$watchApprovals, $async.Stream.fromIterable([request]),
        options: options);
  }

  /// DecideApproval approves or denies one pending write.
  $grpc.ResponseFuture<$0.DecideApprovalResponse> decideApproval(
    $0.DecideApprovalRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$decideApproval, request, options: options);
  }

  /// ListAudit reads the MCP audit log, newest first.
  $grpc.ResponseFuture<$0.ListAuditResponse> listAudit(
    $0.ListAuditRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listAudit, request, options: options);
  }

  // method descriptors

  static final _$session =
      $grpc.ClientMethod<$0.SessionRequest, $0.SessionResponse>(
          '/queravue.v1.McpService/Session',
          ($0.SessionRequest value) => value.writeToBuffer(),
          $0.SessionResponse.fromBuffer);
  static final _$watchApprovals =
      $grpc.ClientMethod<$0.WatchApprovalsRequest, $0.WatchApprovalsResponse>(
          '/queravue.v1.McpService/WatchApprovals',
          ($0.WatchApprovalsRequest value) => value.writeToBuffer(),
          $0.WatchApprovalsResponse.fromBuffer);
  static final _$decideApproval =
      $grpc.ClientMethod<$0.DecideApprovalRequest, $0.DecideApprovalResponse>(
          '/queravue.v1.McpService/DecideApproval',
          ($0.DecideApprovalRequest value) => value.writeToBuffer(),
          $0.DecideApprovalResponse.fromBuffer);
  static final _$listAudit =
      $grpc.ClientMethod<$0.ListAuditRequest, $0.ListAuditResponse>(
          '/queravue.v1.McpService/ListAudit',
          ($0.ListAuditRequest value) => value.writeToBuffer(),
          $0.ListAuditResponse.fromBuffer);
}

@$pb.GrpcServiceName('queravue.v1.McpService')
abstract class McpServiceBase extends $grpc.Service {
  $core.String get $name => 'queravue.v1.McpService';

  McpServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.SessionRequest, $0.SessionResponse>(
        'Session',
        session,
        true,
        true,
        ($core.List<$core.int> value) => $0.SessionRequest.fromBuffer(value),
        ($0.SessionResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.WatchApprovalsRequest,
            $0.WatchApprovalsResponse>(
        'WatchApprovals',
        watchApprovals_Pre,
        false,
        true,
        ($core.List<$core.int> value) =>
            $0.WatchApprovalsRequest.fromBuffer(value),
        ($0.WatchApprovalsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.DecideApprovalRequest,
            $0.DecideApprovalResponse>(
        'DecideApproval',
        decideApproval_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.DecideApprovalRequest.fromBuffer(value),
        ($0.DecideApprovalResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ListAuditRequest, $0.ListAuditResponse>(
        'ListAudit',
        listAudit_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.ListAuditRequest.fromBuffer(value),
        ($0.ListAuditResponse value) => value.writeToBuffer()));
  }

  $async.Stream<$0.SessionResponse> session(
      $grpc.ServiceCall call, $async.Stream<$0.SessionRequest> request);

  $async.Stream<$0.WatchApprovalsResponse> watchApprovals_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.WatchApprovalsRequest> $request) async* {
    yield* watchApprovals($call, await $request);
  }

  $async.Stream<$0.WatchApprovalsResponse> watchApprovals(
      $grpc.ServiceCall call, $0.WatchApprovalsRequest request);

  $async.Future<$0.DecideApprovalResponse> decideApproval_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.DecideApprovalRequest> $request) async {
    return decideApproval($call, await $request);
  }

  $async.Future<$0.DecideApprovalResponse> decideApproval(
      $grpc.ServiceCall call, $0.DecideApprovalRequest request);

  $async.Future<$0.ListAuditResponse> listAudit_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ListAuditRequest> $request) async {
    return listAudit($call, await $request);
  }

  $async.Future<$0.ListAuditResponse> listAudit(
      $grpc.ServiceCall call, $0.ListAuditRequest request);
}
