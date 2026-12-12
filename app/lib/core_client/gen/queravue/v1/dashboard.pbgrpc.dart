// This is a generated file - do not edit.
//
// Generated from queravue/v1/dashboard.proto.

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

import 'dashboard.pb.dart' as $0;

export 'dashboard.pb.dart';

/// DashboardService loads and saves dashboard files and runs their tiles
/// (ADR 0037, 0038). Offered when Hello lists dashboards. Failures the user can
/// act on are returned in-band as DashboardError.
@$pb.GrpcServiceName('queravue.v1.DashboardService')
class DashboardServiceClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  DashboardServiceClient(super.channel, {super.options, super.interceptors});

  /// LoadDashboard reads and validates a .qvdash.json file. It never writes.
  $grpc.ResponseFuture<$0.LoadDashboardResponse> loadDashboard(
    $0.LoadDashboardRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$loadDashboard, request, options: options);
  }

  /// SaveDashboard writes a dashboard atomically with stable key order,
  /// keeping unknown keys of the file it replaces.
  $grpc.ResponseFuture<$0.SaveDashboardResponse> saveDashboard(
    $0.SaveDashboardRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$saveDashboard, request, options: options);
  }

  /// RunTile runs one read-only, bounded tile query on an open session and
  /// returns the whole result. Cancelling the call cancels the statement.
  $grpc.ResponseFuture<$0.RunTileResponse> runTile(
    $0.RunTileRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$runTile, request, options: options);
  }

  /// ListStarters lists the ready-made dashboards core can create.
  $grpc.ResponseFuture<$0.ListStartersResponse> listStarters(
    $0.ListStartersRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listStarters, request, options: options);
  }

  /// CreateFromStarter writes a starter dashboard and its saved queries into a
  /// workspace root. It never overwrites existing files.
  $grpc.ResponseFuture<$0.CreateFromStarterResponse> createFromStarter(
    $0.CreateFromStarterRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$createFromStarter, request, options: options);
  }

  // method descriptors

  static final _$loadDashboard =
      $grpc.ClientMethod<$0.LoadDashboardRequest, $0.LoadDashboardResponse>(
          '/queravue.v1.DashboardService/LoadDashboard',
          ($0.LoadDashboardRequest value) => value.writeToBuffer(),
          $0.LoadDashboardResponse.fromBuffer);
  static final _$saveDashboard =
      $grpc.ClientMethod<$0.SaveDashboardRequest, $0.SaveDashboardResponse>(
          '/queravue.v1.DashboardService/SaveDashboard',
          ($0.SaveDashboardRequest value) => value.writeToBuffer(),
          $0.SaveDashboardResponse.fromBuffer);
  static final _$runTile =
      $grpc.ClientMethod<$0.RunTileRequest, $0.RunTileResponse>(
          '/queravue.v1.DashboardService/RunTile',
          ($0.RunTileRequest value) => value.writeToBuffer(),
          $0.RunTileResponse.fromBuffer);
  static final _$listStarters =
      $grpc.ClientMethod<$0.ListStartersRequest, $0.ListStartersResponse>(
          '/queravue.v1.DashboardService/ListStarters',
          ($0.ListStartersRequest value) => value.writeToBuffer(),
          $0.ListStartersResponse.fromBuffer);
  static final _$createFromStarter = $grpc.ClientMethod<
          $0.CreateFromStarterRequest, $0.CreateFromStarterResponse>(
      '/queravue.v1.DashboardService/CreateFromStarter',
      ($0.CreateFromStarterRequest value) => value.writeToBuffer(),
      $0.CreateFromStarterResponse.fromBuffer);
}

@$pb.GrpcServiceName('queravue.v1.DashboardService')
abstract class DashboardServiceBase extends $grpc.Service {
  $core.String get $name => 'queravue.v1.DashboardService';

  DashboardServiceBase() {
    $addMethod(
        $grpc.ServiceMethod<$0.LoadDashboardRequest, $0.LoadDashboardResponse>(
            'LoadDashboard',
            loadDashboard_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.LoadDashboardRequest.fromBuffer(value),
            ($0.LoadDashboardResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.SaveDashboardRequest, $0.SaveDashboardResponse>(
            'SaveDashboard',
            saveDashboard_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.SaveDashboardRequest.fromBuffer(value),
            ($0.SaveDashboardResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.RunTileRequest, $0.RunTileResponse>(
        'RunTile',
        runTile_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.RunTileRequest.fromBuffer(value),
        ($0.RunTileResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.ListStartersRequest, $0.ListStartersResponse>(
            'ListStarters',
            listStarters_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.ListStartersRequest.fromBuffer(value),
            ($0.ListStartersResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.CreateFromStarterRequest,
            $0.CreateFromStarterResponse>(
        'CreateFromStarter',
        createFromStarter_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.CreateFromStarterRequest.fromBuffer(value),
        ($0.CreateFromStarterResponse value) => value.writeToBuffer()));
  }

  $async.Future<$0.LoadDashboardResponse> loadDashboard_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.LoadDashboardRequest> $request) async {
    return loadDashboard($call, await $request);
  }

  $async.Future<$0.LoadDashboardResponse> loadDashboard(
      $grpc.ServiceCall call, $0.LoadDashboardRequest request);

  $async.Future<$0.SaveDashboardResponse> saveDashboard_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.SaveDashboardRequest> $request) async {
    return saveDashboard($call, await $request);
  }

  $async.Future<$0.SaveDashboardResponse> saveDashboard(
      $grpc.ServiceCall call, $0.SaveDashboardRequest request);

  $async.Future<$0.RunTileResponse> runTile_Pre($grpc.ServiceCall $call,
      $async.Future<$0.RunTileRequest> $request) async {
    return runTile($call, await $request);
  }

  $async.Future<$0.RunTileResponse> runTile(
      $grpc.ServiceCall call, $0.RunTileRequest request);

  $async.Future<$0.ListStartersResponse> listStarters_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.ListStartersRequest> $request) async {
    return listStarters($call, await $request);
  }

  $async.Future<$0.ListStartersResponse> listStarters(
      $grpc.ServiceCall call, $0.ListStartersRequest request);

  $async.Future<$0.CreateFromStarterResponse> createFromStarter_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.CreateFromStarterRequest> $request) async {
    return createFromStarter($call, await $request);
  }

  $async.Future<$0.CreateFromStarterResponse> createFromStarter(
      $grpc.ServiceCall call, $0.CreateFromStarterRequest request);
}
