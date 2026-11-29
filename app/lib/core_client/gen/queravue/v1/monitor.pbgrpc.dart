// This is a generated file - do not edit.
//
// Generated from queravue/v1/monitor.proto.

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

import 'monitor.pb.dart' as $0;

export 'monitor.pb.dart';

/// MonitorService reports server metrics, running activity, slow queries and
/// cluster topology (ADR 0027). Metrics and activity need the "monitor"
/// capability, slow queries "slow_queries" and topology "topology". Sampling
/// uses a separate monitoring connection, so it never waits behind the
/// session's running statement. Failures the user can act on are returned
/// in-band as MonitorError. Unknown sessions are NOT_FOUND and sessions without
/// the needed capability are FAILED_PRECONDITION.
@$pb.GrpcServiceName('queravue.v1.MonitorService')
class MonitorServiceClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  MonitorServiceClient(super.channel, {super.options, super.interceptors});

  /// ListMetrics returns the metrics the session's engine reports.
  $grpc.ResponseFuture<$0.ListMetricsResponse> listMetrics(
    $0.ListMetricsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listMetrics, request, options: options);
  }

  /// WatchMetrics streams samples until the call is cancelled. The first
  /// message is a backfill from the core's recent history.
  $grpc.ResponseStream<$0.WatchMetricsResponse> watchMetrics(
    $0.WatchMetricsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$watchMetrics, $async.Stream.fromIterable([request]),
        options: options);
  }

  /// ListActivity returns the server's sessions and running statements,
  /// without the monitoring connection itself.
  $grpc.ResponseFuture<$0.ListActivityResponse> listActivity(
    $0.ListActivityRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listActivity, request, options: options);
  }

  /// CancelActivity cancels or terminates one running activity. Always needs
  /// confirmed.
  $grpc.ResponseFuture<$0.CancelActivityResponse> cancelActivity(
    $0.CancelActivityRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$cancelActivity, request, options: options);
  }

  /// GetSlowQuerySources reports which slow-query sources exist and whether
  /// they are on.
  $grpc.ResponseFuture<$0.GetSlowQuerySourcesResponse> getSlowQuerySources(
    $0.GetSlowQuerySourcesRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getSlowQuerySources, request, options: options);
  }

  /// ListSlowQueries returns the slowest statements from the available
  /// sources, capped by limit.
  $grpc.ResponseFuture<$0.ListSlowQueriesResponse> listSlowQueries(
    $0.ListSlowQueriesRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listSlowQueries, request, options: options);
  }

  /// GetTopology returns the replica set, sharded cluster or replication
  /// layout the session's server belongs to.
  $grpc.ResponseFuture<$0.GetTopologyResponse> getTopology(
    $0.GetTopologyRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getTopology, request, options: options);
  }

  // method descriptors

  static final _$listMetrics =
      $grpc.ClientMethod<$0.ListMetricsRequest, $0.ListMetricsResponse>(
          '/queravue.v1.MonitorService/ListMetrics',
          ($0.ListMetricsRequest value) => value.writeToBuffer(),
          $0.ListMetricsResponse.fromBuffer);
  static final _$watchMetrics =
      $grpc.ClientMethod<$0.WatchMetricsRequest, $0.WatchMetricsResponse>(
          '/queravue.v1.MonitorService/WatchMetrics',
          ($0.WatchMetricsRequest value) => value.writeToBuffer(),
          $0.WatchMetricsResponse.fromBuffer);
  static final _$listActivity =
      $grpc.ClientMethod<$0.ListActivityRequest, $0.ListActivityResponse>(
          '/queravue.v1.MonitorService/ListActivity',
          ($0.ListActivityRequest value) => value.writeToBuffer(),
          $0.ListActivityResponse.fromBuffer);
  static final _$cancelActivity =
      $grpc.ClientMethod<$0.CancelActivityRequest, $0.CancelActivityResponse>(
          '/queravue.v1.MonitorService/CancelActivity',
          ($0.CancelActivityRequest value) => value.writeToBuffer(),
          $0.CancelActivityResponse.fromBuffer);
  static final _$getSlowQuerySources = $grpc.ClientMethod<
          $0.GetSlowQuerySourcesRequest, $0.GetSlowQuerySourcesResponse>(
      '/queravue.v1.MonitorService/GetSlowQuerySources',
      ($0.GetSlowQuerySourcesRequest value) => value.writeToBuffer(),
      $0.GetSlowQuerySourcesResponse.fromBuffer);
  static final _$listSlowQueries =
      $grpc.ClientMethod<$0.ListSlowQueriesRequest, $0.ListSlowQueriesResponse>(
          '/queravue.v1.MonitorService/ListSlowQueries',
          ($0.ListSlowQueriesRequest value) => value.writeToBuffer(),
          $0.ListSlowQueriesResponse.fromBuffer);
  static final _$getTopology =
      $grpc.ClientMethod<$0.GetTopologyRequest, $0.GetTopologyResponse>(
          '/queravue.v1.MonitorService/GetTopology',
          ($0.GetTopologyRequest value) => value.writeToBuffer(),
          $0.GetTopologyResponse.fromBuffer);
}

@$pb.GrpcServiceName('queravue.v1.MonitorService')
abstract class MonitorServiceBase extends $grpc.Service {
  $core.String get $name => 'queravue.v1.MonitorService';

  MonitorServiceBase() {
    $addMethod(
        $grpc.ServiceMethod<$0.ListMetricsRequest, $0.ListMetricsResponse>(
            'ListMetrics',
            listMetrics_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.ListMetricsRequest.fromBuffer(value),
            ($0.ListMetricsResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.WatchMetricsRequest, $0.WatchMetricsResponse>(
            'WatchMetrics',
            watchMetrics_Pre,
            false,
            true,
            ($core.List<$core.int> value) =>
                $0.WatchMetricsRequest.fromBuffer(value),
            ($0.WatchMetricsResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.ListActivityRequest, $0.ListActivityResponse>(
            'ListActivity',
            listActivity_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.ListActivityRequest.fromBuffer(value),
            ($0.ListActivityResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.CancelActivityRequest,
            $0.CancelActivityResponse>(
        'CancelActivity',
        cancelActivity_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.CancelActivityRequest.fromBuffer(value),
        ($0.CancelActivityResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetSlowQuerySourcesRequest,
            $0.GetSlowQuerySourcesResponse>(
        'GetSlowQuerySources',
        getSlowQuerySources_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetSlowQuerySourcesRequest.fromBuffer(value),
        ($0.GetSlowQuerySourcesResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ListSlowQueriesRequest,
            $0.ListSlowQueriesResponse>(
        'ListSlowQueries',
        listSlowQueries_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.ListSlowQueriesRequest.fromBuffer(value),
        ($0.ListSlowQueriesResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.GetTopologyRequest, $0.GetTopologyResponse>(
            'GetTopology',
            getTopology_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.GetTopologyRequest.fromBuffer(value),
            ($0.GetTopologyResponse value) => value.writeToBuffer()));
  }

  $async.Future<$0.ListMetricsResponse> listMetrics_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ListMetricsRequest> $request) async {
    return listMetrics($call, await $request);
  }

  $async.Future<$0.ListMetricsResponse> listMetrics(
      $grpc.ServiceCall call, $0.ListMetricsRequest request);

  $async.Stream<$0.WatchMetricsResponse> watchMetrics_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.WatchMetricsRequest> $request) async* {
    yield* watchMetrics($call, await $request);
  }

  $async.Stream<$0.WatchMetricsResponse> watchMetrics(
      $grpc.ServiceCall call, $0.WatchMetricsRequest request);

  $async.Future<$0.ListActivityResponse> listActivity_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.ListActivityRequest> $request) async {
    return listActivity($call, await $request);
  }

  $async.Future<$0.ListActivityResponse> listActivity(
      $grpc.ServiceCall call, $0.ListActivityRequest request);

  $async.Future<$0.CancelActivityResponse> cancelActivity_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.CancelActivityRequest> $request) async {
    return cancelActivity($call, await $request);
  }

  $async.Future<$0.CancelActivityResponse> cancelActivity(
      $grpc.ServiceCall call, $0.CancelActivityRequest request);

  $async.Future<$0.GetSlowQuerySourcesResponse> getSlowQuerySources_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetSlowQuerySourcesRequest> $request) async {
    return getSlowQuerySources($call, await $request);
  }

  $async.Future<$0.GetSlowQuerySourcesResponse> getSlowQuerySources(
      $grpc.ServiceCall call, $0.GetSlowQuerySourcesRequest request);

  $async.Future<$0.ListSlowQueriesResponse> listSlowQueries_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.ListSlowQueriesRequest> $request) async {
    return listSlowQueries($call, await $request);
  }

  $async.Future<$0.ListSlowQueriesResponse> listSlowQueries(
      $grpc.ServiceCall call, $0.ListSlowQueriesRequest request);

  $async.Future<$0.GetTopologyResponse> getTopology_Pre($grpc.ServiceCall $call,
      $async.Future<$0.GetTopologyRequest> $request) async {
    return getTopology($call, await $request);
  }

  $async.Future<$0.GetTopologyResponse> getTopology(
      $grpc.ServiceCall call, $0.GetTopologyRequest request);
}
