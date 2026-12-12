// This is a generated file - do not edit.
//
// Generated from queravue/v1/compare.proto.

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

import 'compare.pb.dart' as $0;

export 'compare.pb.dart';

/// CompareService diffs schemas and data of two connections and applies the
/// result (ADR 0034, 0035). Offered when Hello lists compare_schema or
/// compare_data. Failures the user can act on are returned in-band as
/// CompareError.
@$pb.GrpcServiceName('queravue.v1.CompareService')
class CompareServiceClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  CompareServiceClient(super.channel, {super.options, super.interceptors});

  /// StartSchemaDiff reads both catalogs and streams progress, then a summary.
  $grpc.ResponseStream<$0.StartSchemaDiffResponse> startSchemaDiff(
    $0.StartSchemaDiffRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$startSchemaDiff, $async.Stream.fromIterable([request]),
        options: options);
  }

  /// GetSchemaDiff pages the changes of a finished diff.
  $grpc.ResponseFuture<$0.GetSchemaDiffResponse> getSchemaDiff(
    $0.GetSchemaDiffRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getSchemaDiff, request, options: options);
  }

  /// BuildMigration turns the selected changes into statements without running them.
  $grpc.ResponseFuture<$0.BuildMigrationResponse> buildMigration(
    $0.BuildMigrationRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$buildMigration, request, options: options);
  }

  /// ApplyMigration runs the migration on the target.
  $grpc.ResponseFuture<$0.ApplyMigrationResponse> applyMigration(
    $0.ApplyMigrationRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$applyMigration, request, options: options);
  }

  /// ProposeTablePairs matches tables and columns of two sides by name and schema diff.
  $grpc.ResponseFuture<$0.ProposeTablePairsResponse> proposeTablePairs(
    $0.ProposeTablePairsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$proposeTablePairs, request, options: options);
  }

  /// StartDataDiff compares the pairs and streams progress with per-pair counts.
  $grpc.ResponseStream<$0.StartDataDiffResponse> startDataDiff(
    $0.StartDataDiffRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$startDataDiff, $async.Stream.fromIterable([request]),
        options: options);
  }

  /// ListDiffRows pages the differing keys of one pair.
  $grpc.ResponseFuture<$0.ListDiffRowsResponse> listDiffRows(
    $0.ListDiffRowsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listDiffRows, request, options: options);
  }

  /// GetRowPairs reads the full source and target rows for keys, on demand.
  $grpc.ResponseFuture<$0.GetRowPairsResponse> getRowPairs(
    $0.GetRowPairsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getRowPairs, request, options: options);
  }

  /// BuildSyncScript renders the sync plan as SQL or shell text for review.
  $grpc.ResponseFuture<$0.BuildSyncScriptResponse> buildSyncScript(
    $0.BuildSyncScriptRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$buildSyncScript, request, options: options);
  }

  /// ApplySync applies the sync plan to the target and streams progress.
  $grpc.ResponseStream<$0.ApplySyncResponse> applySync(
    $0.ApplySyncRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$applySync, $async.Stream.fromIterable([request]),
        options: options);
  }

  /// CloseDiff releases a diff and deletes its on-disk file.
  $grpc.ResponseFuture<$0.CloseDiffResponse> closeDiff(
    $0.CloseDiffRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$closeDiff, request, options: options);
  }

  // method descriptors

  static final _$startSchemaDiff =
      $grpc.ClientMethod<$0.StartSchemaDiffRequest, $0.StartSchemaDiffResponse>(
          '/queravue.v1.CompareService/StartSchemaDiff',
          ($0.StartSchemaDiffRequest value) => value.writeToBuffer(),
          $0.StartSchemaDiffResponse.fromBuffer);
  static final _$getSchemaDiff =
      $grpc.ClientMethod<$0.GetSchemaDiffRequest, $0.GetSchemaDiffResponse>(
          '/queravue.v1.CompareService/GetSchemaDiff',
          ($0.GetSchemaDiffRequest value) => value.writeToBuffer(),
          $0.GetSchemaDiffResponse.fromBuffer);
  static final _$buildMigration =
      $grpc.ClientMethod<$0.BuildMigrationRequest, $0.BuildMigrationResponse>(
          '/queravue.v1.CompareService/BuildMigration',
          ($0.BuildMigrationRequest value) => value.writeToBuffer(),
          $0.BuildMigrationResponse.fromBuffer);
  static final _$applyMigration =
      $grpc.ClientMethod<$0.ApplyMigrationRequest, $0.ApplyMigrationResponse>(
          '/queravue.v1.CompareService/ApplyMigration',
          ($0.ApplyMigrationRequest value) => value.writeToBuffer(),
          $0.ApplyMigrationResponse.fromBuffer);
  static final _$proposeTablePairs = $grpc.ClientMethod<
          $0.ProposeTablePairsRequest, $0.ProposeTablePairsResponse>(
      '/queravue.v1.CompareService/ProposeTablePairs',
      ($0.ProposeTablePairsRequest value) => value.writeToBuffer(),
      $0.ProposeTablePairsResponse.fromBuffer);
  static final _$startDataDiff =
      $grpc.ClientMethod<$0.StartDataDiffRequest, $0.StartDataDiffResponse>(
          '/queravue.v1.CompareService/StartDataDiff',
          ($0.StartDataDiffRequest value) => value.writeToBuffer(),
          $0.StartDataDiffResponse.fromBuffer);
  static final _$listDiffRows =
      $grpc.ClientMethod<$0.ListDiffRowsRequest, $0.ListDiffRowsResponse>(
          '/queravue.v1.CompareService/ListDiffRows',
          ($0.ListDiffRowsRequest value) => value.writeToBuffer(),
          $0.ListDiffRowsResponse.fromBuffer);
  static final _$getRowPairs =
      $grpc.ClientMethod<$0.GetRowPairsRequest, $0.GetRowPairsResponse>(
          '/queravue.v1.CompareService/GetRowPairs',
          ($0.GetRowPairsRequest value) => value.writeToBuffer(),
          $0.GetRowPairsResponse.fromBuffer);
  static final _$buildSyncScript =
      $grpc.ClientMethod<$0.BuildSyncScriptRequest, $0.BuildSyncScriptResponse>(
          '/queravue.v1.CompareService/BuildSyncScript',
          ($0.BuildSyncScriptRequest value) => value.writeToBuffer(),
          $0.BuildSyncScriptResponse.fromBuffer);
  static final _$applySync =
      $grpc.ClientMethod<$0.ApplySyncRequest, $0.ApplySyncResponse>(
          '/queravue.v1.CompareService/ApplySync',
          ($0.ApplySyncRequest value) => value.writeToBuffer(),
          $0.ApplySyncResponse.fromBuffer);
  static final _$closeDiff =
      $grpc.ClientMethod<$0.CloseDiffRequest, $0.CloseDiffResponse>(
          '/queravue.v1.CompareService/CloseDiff',
          ($0.CloseDiffRequest value) => value.writeToBuffer(),
          $0.CloseDiffResponse.fromBuffer);
}

@$pb.GrpcServiceName('queravue.v1.CompareService')
abstract class CompareServiceBase extends $grpc.Service {
  $core.String get $name => 'queravue.v1.CompareService';

  CompareServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.StartSchemaDiffRequest,
            $0.StartSchemaDiffResponse>(
        'StartSchemaDiff',
        startSchemaDiff_Pre,
        false,
        true,
        ($core.List<$core.int> value) =>
            $0.StartSchemaDiffRequest.fromBuffer(value),
        ($0.StartSchemaDiffResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.GetSchemaDiffRequest, $0.GetSchemaDiffResponse>(
            'GetSchemaDiff',
            getSchemaDiff_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.GetSchemaDiffRequest.fromBuffer(value),
            ($0.GetSchemaDiffResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.BuildMigrationRequest,
            $0.BuildMigrationResponse>(
        'BuildMigration',
        buildMigration_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.BuildMigrationRequest.fromBuffer(value),
        ($0.BuildMigrationResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ApplyMigrationRequest,
            $0.ApplyMigrationResponse>(
        'ApplyMigration',
        applyMigration_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.ApplyMigrationRequest.fromBuffer(value),
        ($0.ApplyMigrationResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ProposeTablePairsRequest,
            $0.ProposeTablePairsResponse>(
        'ProposeTablePairs',
        proposeTablePairs_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.ProposeTablePairsRequest.fromBuffer(value),
        ($0.ProposeTablePairsResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.StartDataDiffRequest, $0.StartDataDiffResponse>(
            'StartDataDiff',
            startDataDiff_Pre,
            false,
            true,
            ($core.List<$core.int> value) =>
                $0.StartDataDiffRequest.fromBuffer(value),
            ($0.StartDataDiffResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.ListDiffRowsRequest, $0.ListDiffRowsResponse>(
            'ListDiffRows',
            listDiffRows_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.ListDiffRowsRequest.fromBuffer(value),
            ($0.ListDiffRowsResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.GetRowPairsRequest, $0.GetRowPairsResponse>(
            'GetRowPairs',
            getRowPairs_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.GetRowPairsRequest.fromBuffer(value),
            ($0.GetRowPairsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.BuildSyncScriptRequest,
            $0.BuildSyncScriptResponse>(
        'BuildSyncScript',
        buildSyncScript_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.BuildSyncScriptRequest.fromBuffer(value),
        ($0.BuildSyncScriptResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ApplySyncRequest, $0.ApplySyncResponse>(
        'ApplySync',
        applySync_Pre,
        false,
        true,
        ($core.List<$core.int> value) => $0.ApplySyncRequest.fromBuffer(value),
        ($0.ApplySyncResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.CloseDiffRequest, $0.CloseDiffResponse>(
        'CloseDiff',
        closeDiff_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.CloseDiffRequest.fromBuffer(value),
        ($0.CloseDiffResponse value) => value.writeToBuffer()));
  }

  $async.Stream<$0.StartSchemaDiffResponse> startSchemaDiff_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.StartSchemaDiffRequest> $request) async* {
    yield* startSchemaDiff($call, await $request);
  }

  $async.Stream<$0.StartSchemaDiffResponse> startSchemaDiff(
      $grpc.ServiceCall call, $0.StartSchemaDiffRequest request);

  $async.Future<$0.GetSchemaDiffResponse> getSchemaDiff_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetSchemaDiffRequest> $request) async {
    return getSchemaDiff($call, await $request);
  }

  $async.Future<$0.GetSchemaDiffResponse> getSchemaDiff(
      $grpc.ServiceCall call, $0.GetSchemaDiffRequest request);

  $async.Future<$0.BuildMigrationResponse> buildMigration_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.BuildMigrationRequest> $request) async {
    return buildMigration($call, await $request);
  }

  $async.Future<$0.BuildMigrationResponse> buildMigration(
      $grpc.ServiceCall call, $0.BuildMigrationRequest request);

  $async.Future<$0.ApplyMigrationResponse> applyMigration_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.ApplyMigrationRequest> $request) async {
    return applyMigration($call, await $request);
  }

  $async.Future<$0.ApplyMigrationResponse> applyMigration(
      $grpc.ServiceCall call, $0.ApplyMigrationRequest request);

  $async.Future<$0.ProposeTablePairsResponse> proposeTablePairs_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.ProposeTablePairsRequest> $request) async {
    return proposeTablePairs($call, await $request);
  }

  $async.Future<$0.ProposeTablePairsResponse> proposeTablePairs(
      $grpc.ServiceCall call, $0.ProposeTablePairsRequest request);

  $async.Stream<$0.StartDataDiffResponse> startDataDiff_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.StartDataDiffRequest> $request) async* {
    yield* startDataDiff($call, await $request);
  }

  $async.Stream<$0.StartDataDiffResponse> startDataDiff(
      $grpc.ServiceCall call, $0.StartDataDiffRequest request);

  $async.Future<$0.ListDiffRowsResponse> listDiffRows_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.ListDiffRowsRequest> $request) async {
    return listDiffRows($call, await $request);
  }

  $async.Future<$0.ListDiffRowsResponse> listDiffRows(
      $grpc.ServiceCall call, $0.ListDiffRowsRequest request);

  $async.Future<$0.GetRowPairsResponse> getRowPairs_Pre($grpc.ServiceCall $call,
      $async.Future<$0.GetRowPairsRequest> $request) async {
    return getRowPairs($call, await $request);
  }

  $async.Future<$0.GetRowPairsResponse> getRowPairs(
      $grpc.ServiceCall call, $0.GetRowPairsRequest request);

  $async.Future<$0.BuildSyncScriptResponse> buildSyncScript_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.BuildSyncScriptRequest> $request) async {
    return buildSyncScript($call, await $request);
  }

  $async.Future<$0.BuildSyncScriptResponse> buildSyncScript(
      $grpc.ServiceCall call, $0.BuildSyncScriptRequest request);

  $async.Stream<$0.ApplySyncResponse> applySync_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ApplySyncRequest> $request) async* {
    yield* applySync($call, await $request);
  }

  $async.Stream<$0.ApplySyncResponse> applySync(
      $grpc.ServiceCall call, $0.ApplySyncRequest request);

  $async.Future<$0.CloseDiffResponse> closeDiff_Pre($grpc.ServiceCall $call,
      $async.Future<$0.CloseDiffRequest> $request) async {
    return closeDiff($call, await $request);
  }

  $async.Future<$0.CloseDiffResponse> closeDiff(
      $grpc.ServiceCall call, $0.CloseDiffRequest request);
}

/// SyncService manages the checks and slot of a real-time sync job (ADR 0036).
/// Offered when Hello lists sync_pg or sync_mongo.
@$pb.GrpcServiceName('queravue.v1.SyncService')
class SyncServiceClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  SyncServiceClient(super.channel, {super.options, super.interceptors});

  /// Preflight checks a sync spec and returns each check with its fix.
  $grpc.ResponseFuture<$0.PreflightResponse> preflight(
    $0.PreflightRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$preflight, request, options: options);
  }

  /// GetSyncStatus streams rate, lag, retained WAL and the last checkpoint.
  $grpc.ResponseStream<$0.GetSyncStatusResponse> getSyncStatus(
    $0.GetSyncStatusRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$getSyncStatus, $async.Stream.fromIterable([request]),
        options: options);
  }

  /// DropSlot drops the job's slot and publication on the source.
  $grpc.ResponseFuture<$0.DropSlotResponse> dropSlot(
    $0.DropSlotRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$dropSlot, request, options: options);
  }

  /// DropOrphan drops a queravue_* slot and publication that no job owns.
  $grpc.ResponseFuture<$0.DropOrphanResponse> dropOrphan(
    $0.DropOrphanRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$dropOrphan, request, options: options);
  }

  // method descriptors

  static final _$preflight =
      $grpc.ClientMethod<$0.PreflightRequest, $0.PreflightResponse>(
          '/queravue.v1.SyncService/Preflight',
          ($0.PreflightRequest value) => value.writeToBuffer(),
          $0.PreflightResponse.fromBuffer);
  static final _$getSyncStatus =
      $grpc.ClientMethod<$0.GetSyncStatusRequest, $0.GetSyncStatusResponse>(
          '/queravue.v1.SyncService/GetSyncStatus',
          ($0.GetSyncStatusRequest value) => value.writeToBuffer(),
          $0.GetSyncStatusResponse.fromBuffer);
  static final _$dropSlot =
      $grpc.ClientMethod<$0.DropSlotRequest, $0.DropSlotResponse>(
          '/queravue.v1.SyncService/DropSlot',
          ($0.DropSlotRequest value) => value.writeToBuffer(),
          $0.DropSlotResponse.fromBuffer);
  static final _$dropOrphan =
      $grpc.ClientMethod<$0.DropOrphanRequest, $0.DropOrphanResponse>(
          '/queravue.v1.SyncService/DropOrphan',
          ($0.DropOrphanRequest value) => value.writeToBuffer(),
          $0.DropOrphanResponse.fromBuffer);
}

@$pb.GrpcServiceName('queravue.v1.SyncService')
abstract class SyncServiceBase extends $grpc.Service {
  $core.String get $name => 'queravue.v1.SyncService';

  SyncServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.PreflightRequest, $0.PreflightResponse>(
        'Preflight',
        preflight_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.PreflightRequest.fromBuffer(value),
        ($0.PreflightResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.GetSyncStatusRequest, $0.GetSyncStatusResponse>(
            'GetSyncStatus',
            getSyncStatus_Pre,
            false,
            true,
            ($core.List<$core.int> value) =>
                $0.GetSyncStatusRequest.fromBuffer(value),
            ($0.GetSyncStatusResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.DropSlotRequest, $0.DropSlotResponse>(
        'DropSlot',
        dropSlot_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.DropSlotRequest.fromBuffer(value),
        ($0.DropSlotResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.DropOrphanRequest, $0.DropOrphanResponse>(
        'DropOrphan',
        dropOrphan_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.DropOrphanRequest.fromBuffer(value),
        ($0.DropOrphanResponse value) => value.writeToBuffer()));
  }

  $async.Future<$0.PreflightResponse> preflight_Pre($grpc.ServiceCall $call,
      $async.Future<$0.PreflightRequest> $request) async {
    return preflight($call, await $request);
  }

  $async.Future<$0.PreflightResponse> preflight(
      $grpc.ServiceCall call, $0.PreflightRequest request);

  $async.Stream<$0.GetSyncStatusResponse> getSyncStatus_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetSyncStatusRequest> $request) async* {
    yield* getSyncStatus($call, await $request);
  }

  $async.Stream<$0.GetSyncStatusResponse> getSyncStatus(
      $grpc.ServiceCall call, $0.GetSyncStatusRequest request);

  $async.Future<$0.DropSlotResponse> dropSlot_Pre($grpc.ServiceCall $call,
      $async.Future<$0.DropSlotRequest> $request) async {
    return dropSlot($call, await $request);
  }

  $async.Future<$0.DropSlotResponse> dropSlot(
      $grpc.ServiceCall call, $0.DropSlotRequest request);

  $async.Future<$0.DropOrphanResponse> dropOrphan_Pre($grpc.ServiceCall $call,
      $async.Future<$0.DropOrphanRequest> $request) async {
    return dropOrphan($call, await $request);
  }

  $async.Future<$0.DropOrphanResponse> dropOrphan(
      $grpc.ServiceCall call, $0.DropOrphanRequest request);
}
