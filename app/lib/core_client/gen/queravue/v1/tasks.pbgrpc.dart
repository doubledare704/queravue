// This is a generated file - do not edit.
//
// Generated from queravue/v1/tasks.proto.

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

import 'tasks.pb.dart' as $0;

export 'tasks.pb.dart';

/// TaskService manages scheduled jobs, their runs and logs, notification
/// channels and output roots (ADR 0030 to 0033).
///
/// Failures the user can act on are returned in-band as TaskError. An unknown
/// id is NOT_FOUND; a core without the "tasks" capability is
/// FAILED_PRECONDITION.
@$pb.GrpcServiceName('queravue.v1.TaskService')
class TaskServiceClient extends $grpc.Client {
  /// The hostname for this service.
  static const $core.String defaultHost = '';

  /// OAuth scopes needed for the client.
  static const $core.List<$core.String> oauthScopes = [
    '',
  ];

  TaskServiceClient(super.channel, {super.options, super.interceptors});

  /// GetTaskCapabilities lists what this core build can schedule.
  $grpc.ResponseFuture<$0.GetTaskCapabilitiesResponse> getTaskCapabilities(
    $0.GetTaskCapabilitiesRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getTaskCapabilities, request, options: options);
  }

  /// ListJobs returns every job definition, including invalid ones.
  $grpc.ResponseFuture<$0.ListJobsResponse> listJobs(
    $0.ListJobsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listJobs, request, options: options);
  }

  /// GetJob returns one job.
  $grpc.ResponseFuture<$0.GetJobResponse> getJob(
    $0.GetJobRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getJob, request, options: options);
  }

  /// CreateJob validates and stores a job. A job that can write to a
  /// production connection returns CONFIRMATION_REQUIRED until confirmed.
  $grpc.ResponseFuture<$0.CreateJobResponse> createJob(
    $0.CreateJobRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$createJob, request, options: options);
  }

  /// UpdateJob replaces a job when expected_version matches (else CONFLICT).
  $grpc.ResponseFuture<$0.UpdateJobResponse> updateJob(
    $0.UpdateJobRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$updateJob, request, options: options);
  }

  /// DeleteJob removes a job and its runs.
  $grpc.ResponseFuture<$0.DeleteJobResponse> deleteJob(
    $0.DeleteJobRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$deleteJob, request, options: options);
  }

  /// SetJobEnabled turns a job on or off. Enabling may need confirmation.
  $grpc.ResponseFuture<$0.SetJobEnabledResponse> setJobEnabled(
    $0.SetJobEnabledRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$setJobEnabled, request, options: options);
  }

  /// ValidateJob checks a job without storing or running it.
  $grpc.ResponseFuture<$0.ValidateJobResponse> validateJob(
    $0.ValidateJobRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$validateJob, request, options: options);
  }

  /// PreviewSchedule returns the next fire instants of triggers in their
  /// zones with their UTC offsets, so DST is visible before saving.
  $grpc.ResponseFuture<$0.PreviewScheduleResponse> previewSchedule(
    $0.PreviewScheduleRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$previewSchedule, request, options: options);
  }

  /// RunJobNow queues a manual run and returns its id.
  $grpc.ResponseFuture<$0.RunJobNowResponse> runJobNow(
    $0.RunJobNowRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$runJobNow, request, options: options);
  }

  /// CancelRun cancels a queued or running run.
  $grpc.ResponseFuture<$0.CancelRunResponse> cancelRun(
    $0.CancelRunRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$cancelRun, request, options: options);
  }

  /// ListRuns pages run summaries, newest first.
  $grpc.ResponseFuture<$0.ListRunsResponse> listRuns(
    $0.ListRunsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listRuns, request, options: options);
  }

  /// GetRun returns one run with its summary and deliveries.
  $grpc.ResponseFuture<$0.GetRunResponse> getRun(
    $0.GetRunRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getRun, request, options: options);
  }

  /// StreamRunLogs replays stored lines from from_seq, then follows a live
  /// run until it ends or the client cancels. A finished run replays and ends.
  $grpc.ResponseStream<$0.StreamRunLogsResponse> streamRunLogs(
    $0.StreamRunLogsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$streamRunLogs, $async.Stream.fromIterable([request]),
        options: options);
  }

  /// WatchTasks sends a snapshot of jobs and active runs, then job and run
  /// events until the client cancels.
  $grpc.ResponseStream<$0.WatchTasksResponse> watchTasks(
    $0.WatchTasksRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createStreamingCall(
        _$watchTasks, $async.Stream.fromIterable([request]),
        options: options);
  }

  /// PruneRuns deletes finished runs of one job, or of all jobs.
  $grpc.ResponseFuture<$0.PruneRunsResponse> pruneRuns(
    $0.PruneRunsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$pruneRuns, request, options: options);
  }

  /// ListChannels returns notification channels without their secrets.
  $grpc.ResponseFuture<$0.ListChannelsResponse> listChannels(
    $0.ListChannelsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$listChannels, request, options: options);
  }

  /// SaveChannel creates or updates a channel and stores its secrets in the
  /// keychain.
  $grpc.ResponseFuture<$0.SaveChannelResponse> saveChannel(
    $0.SaveChannelRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$saveChannel, request, options: options);
  }

  /// DeleteChannel removes a channel, its secrets and its rules.
  $grpc.ResponseFuture<$0.DeleteChannelResponse> deleteChannel(
    $0.DeleteChannelRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$deleteChannel, request, options: options);
  }

  /// TestChannel sends a sample event through a channel.
  $grpc.ResponseFuture<$0.TestChannelResponse> testChannel(
    $0.TestChannelRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$testChannel, request, options: options);
  }

  /// GetOutputRoots returns the directories jobs may read and write.
  $grpc.ResponseFuture<$0.GetOutputRootsResponse> getOutputRoots(
    $0.GetOutputRootsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$getOutputRoots, request, options: options);
  }

  /// SetOutputRoots replaces the approved directories.
  $grpc.ResponseFuture<$0.SetOutputRootsResponse> setOutputRoots(
    $0.SetOutputRootsRequest request, {
    $grpc.CallOptions? options,
  }) {
    return $createUnaryCall(_$setOutputRoots, request, options: options);
  }

  // method descriptors

  static final _$getTaskCapabilities = $grpc.ClientMethod<
          $0.GetTaskCapabilitiesRequest, $0.GetTaskCapabilitiesResponse>(
      '/queravue.v1.TaskService/GetTaskCapabilities',
      ($0.GetTaskCapabilitiesRequest value) => value.writeToBuffer(),
      $0.GetTaskCapabilitiesResponse.fromBuffer);
  static final _$listJobs =
      $grpc.ClientMethod<$0.ListJobsRequest, $0.ListJobsResponse>(
          '/queravue.v1.TaskService/ListJobs',
          ($0.ListJobsRequest value) => value.writeToBuffer(),
          $0.ListJobsResponse.fromBuffer);
  static final _$getJob =
      $grpc.ClientMethod<$0.GetJobRequest, $0.GetJobResponse>(
          '/queravue.v1.TaskService/GetJob',
          ($0.GetJobRequest value) => value.writeToBuffer(),
          $0.GetJobResponse.fromBuffer);
  static final _$createJob =
      $grpc.ClientMethod<$0.CreateJobRequest, $0.CreateJobResponse>(
          '/queravue.v1.TaskService/CreateJob',
          ($0.CreateJobRequest value) => value.writeToBuffer(),
          $0.CreateJobResponse.fromBuffer);
  static final _$updateJob =
      $grpc.ClientMethod<$0.UpdateJobRequest, $0.UpdateJobResponse>(
          '/queravue.v1.TaskService/UpdateJob',
          ($0.UpdateJobRequest value) => value.writeToBuffer(),
          $0.UpdateJobResponse.fromBuffer);
  static final _$deleteJob =
      $grpc.ClientMethod<$0.DeleteJobRequest, $0.DeleteJobResponse>(
          '/queravue.v1.TaskService/DeleteJob',
          ($0.DeleteJobRequest value) => value.writeToBuffer(),
          $0.DeleteJobResponse.fromBuffer);
  static final _$setJobEnabled =
      $grpc.ClientMethod<$0.SetJobEnabledRequest, $0.SetJobEnabledResponse>(
          '/queravue.v1.TaskService/SetJobEnabled',
          ($0.SetJobEnabledRequest value) => value.writeToBuffer(),
          $0.SetJobEnabledResponse.fromBuffer);
  static final _$validateJob =
      $grpc.ClientMethod<$0.ValidateJobRequest, $0.ValidateJobResponse>(
          '/queravue.v1.TaskService/ValidateJob',
          ($0.ValidateJobRequest value) => value.writeToBuffer(),
          $0.ValidateJobResponse.fromBuffer);
  static final _$previewSchedule =
      $grpc.ClientMethod<$0.PreviewScheduleRequest, $0.PreviewScheduleResponse>(
          '/queravue.v1.TaskService/PreviewSchedule',
          ($0.PreviewScheduleRequest value) => value.writeToBuffer(),
          $0.PreviewScheduleResponse.fromBuffer);
  static final _$runJobNow =
      $grpc.ClientMethod<$0.RunJobNowRequest, $0.RunJobNowResponse>(
          '/queravue.v1.TaskService/RunJobNow',
          ($0.RunJobNowRequest value) => value.writeToBuffer(),
          $0.RunJobNowResponse.fromBuffer);
  static final _$cancelRun =
      $grpc.ClientMethod<$0.CancelRunRequest, $0.CancelRunResponse>(
          '/queravue.v1.TaskService/CancelRun',
          ($0.CancelRunRequest value) => value.writeToBuffer(),
          $0.CancelRunResponse.fromBuffer);
  static final _$listRuns =
      $grpc.ClientMethod<$0.ListRunsRequest, $0.ListRunsResponse>(
          '/queravue.v1.TaskService/ListRuns',
          ($0.ListRunsRequest value) => value.writeToBuffer(),
          $0.ListRunsResponse.fromBuffer);
  static final _$getRun =
      $grpc.ClientMethod<$0.GetRunRequest, $0.GetRunResponse>(
          '/queravue.v1.TaskService/GetRun',
          ($0.GetRunRequest value) => value.writeToBuffer(),
          $0.GetRunResponse.fromBuffer);
  static final _$streamRunLogs =
      $grpc.ClientMethod<$0.StreamRunLogsRequest, $0.StreamRunLogsResponse>(
          '/queravue.v1.TaskService/StreamRunLogs',
          ($0.StreamRunLogsRequest value) => value.writeToBuffer(),
          $0.StreamRunLogsResponse.fromBuffer);
  static final _$watchTasks =
      $grpc.ClientMethod<$0.WatchTasksRequest, $0.WatchTasksResponse>(
          '/queravue.v1.TaskService/WatchTasks',
          ($0.WatchTasksRequest value) => value.writeToBuffer(),
          $0.WatchTasksResponse.fromBuffer);
  static final _$pruneRuns =
      $grpc.ClientMethod<$0.PruneRunsRequest, $0.PruneRunsResponse>(
          '/queravue.v1.TaskService/PruneRuns',
          ($0.PruneRunsRequest value) => value.writeToBuffer(),
          $0.PruneRunsResponse.fromBuffer);
  static final _$listChannels =
      $grpc.ClientMethod<$0.ListChannelsRequest, $0.ListChannelsResponse>(
          '/queravue.v1.TaskService/ListChannels',
          ($0.ListChannelsRequest value) => value.writeToBuffer(),
          $0.ListChannelsResponse.fromBuffer);
  static final _$saveChannel =
      $grpc.ClientMethod<$0.SaveChannelRequest, $0.SaveChannelResponse>(
          '/queravue.v1.TaskService/SaveChannel',
          ($0.SaveChannelRequest value) => value.writeToBuffer(),
          $0.SaveChannelResponse.fromBuffer);
  static final _$deleteChannel =
      $grpc.ClientMethod<$0.DeleteChannelRequest, $0.DeleteChannelResponse>(
          '/queravue.v1.TaskService/DeleteChannel',
          ($0.DeleteChannelRequest value) => value.writeToBuffer(),
          $0.DeleteChannelResponse.fromBuffer);
  static final _$testChannel =
      $grpc.ClientMethod<$0.TestChannelRequest, $0.TestChannelResponse>(
          '/queravue.v1.TaskService/TestChannel',
          ($0.TestChannelRequest value) => value.writeToBuffer(),
          $0.TestChannelResponse.fromBuffer);
  static final _$getOutputRoots =
      $grpc.ClientMethod<$0.GetOutputRootsRequest, $0.GetOutputRootsResponse>(
          '/queravue.v1.TaskService/GetOutputRoots',
          ($0.GetOutputRootsRequest value) => value.writeToBuffer(),
          $0.GetOutputRootsResponse.fromBuffer);
  static final _$setOutputRoots =
      $grpc.ClientMethod<$0.SetOutputRootsRequest, $0.SetOutputRootsResponse>(
          '/queravue.v1.TaskService/SetOutputRoots',
          ($0.SetOutputRootsRequest value) => value.writeToBuffer(),
          $0.SetOutputRootsResponse.fromBuffer);
}

@$pb.GrpcServiceName('queravue.v1.TaskService')
abstract class TaskServiceBase extends $grpc.Service {
  $core.String get $name => 'queravue.v1.TaskService';

  TaskServiceBase() {
    $addMethod($grpc.ServiceMethod<$0.GetTaskCapabilitiesRequest,
            $0.GetTaskCapabilitiesResponse>(
        'GetTaskCapabilities',
        getTaskCapabilities_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetTaskCapabilitiesRequest.fromBuffer(value),
        ($0.GetTaskCapabilitiesResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ListJobsRequest, $0.ListJobsResponse>(
        'ListJobs',
        listJobs_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.ListJobsRequest.fromBuffer(value),
        ($0.ListJobsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetJobRequest, $0.GetJobResponse>(
        'GetJob',
        getJob_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.GetJobRequest.fromBuffer(value),
        ($0.GetJobResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.CreateJobRequest, $0.CreateJobResponse>(
        'CreateJob',
        createJob_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.CreateJobRequest.fromBuffer(value),
        ($0.CreateJobResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.UpdateJobRequest, $0.UpdateJobResponse>(
        'UpdateJob',
        updateJob_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.UpdateJobRequest.fromBuffer(value),
        ($0.UpdateJobResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.DeleteJobRequest, $0.DeleteJobResponse>(
        'DeleteJob',
        deleteJob_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.DeleteJobRequest.fromBuffer(value),
        ($0.DeleteJobResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.SetJobEnabledRequest, $0.SetJobEnabledResponse>(
            'SetJobEnabled',
            setJobEnabled_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.SetJobEnabledRequest.fromBuffer(value),
            ($0.SetJobEnabledResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.ValidateJobRequest, $0.ValidateJobResponse>(
            'ValidateJob',
            validateJob_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.ValidateJobRequest.fromBuffer(value),
            ($0.ValidateJobResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.PreviewScheduleRequest,
            $0.PreviewScheduleResponse>(
        'PreviewSchedule',
        previewSchedule_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.PreviewScheduleRequest.fromBuffer(value),
        ($0.PreviewScheduleResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.RunJobNowRequest, $0.RunJobNowResponse>(
        'RunJobNow',
        runJobNow_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.RunJobNowRequest.fromBuffer(value),
        ($0.RunJobNowResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.CancelRunRequest, $0.CancelRunResponse>(
        'CancelRun',
        cancelRun_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.CancelRunRequest.fromBuffer(value),
        ($0.CancelRunResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.ListRunsRequest, $0.ListRunsResponse>(
        'ListRuns',
        listRuns_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.ListRunsRequest.fromBuffer(value),
        ($0.ListRunsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetRunRequest, $0.GetRunResponse>(
        'GetRun',
        getRun_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.GetRunRequest.fromBuffer(value),
        ($0.GetRunResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.StreamRunLogsRequest, $0.StreamRunLogsResponse>(
            'StreamRunLogs',
            streamRunLogs_Pre,
            false,
            true,
            ($core.List<$core.int> value) =>
                $0.StreamRunLogsRequest.fromBuffer(value),
            ($0.StreamRunLogsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.WatchTasksRequest, $0.WatchTasksResponse>(
        'WatchTasks',
        watchTasks_Pre,
        false,
        true,
        ($core.List<$core.int> value) => $0.WatchTasksRequest.fromBuffer(value),
        ($0.WatchTasksResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.PruneRunsRequest, $0.PruneRunsResponse>(
        'PruneRuns',
        pruneRuns_Pre,
        false,
        false,
        ($core.List<$core.int> value) => $0.PruneRunsRequest.fromBuffer(value),
        ($0.PruneRunsResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.ListChannelsRequest, $0.ListChannelsResponse>(
            'ListChannels',
            listChannels_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.ListChannelsRequest.fromBuffer(value),
            ($0.ListChannelsResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.SaveChannelRequest, $0.SaveChannelResponse>(
            'SaveChannel',
            saveChannel_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.SaveChannelRequest.fromBuffer(value),
            ($0.SaveChannelResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.DeleteChannelRequest, $0.DeleteChannelResponse>(
            'DeleteChannel',
            deleteChannel_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.DeleteChannelRequest.fromBuffer(value),
            ($0.DeleteChannelResponse value) => value.writeToBuffer()));
    $addMethod(
        $grpc.ServiceMethod<$0.TestChannelRequest, $0.TestChannelResponse>(
            'TestChannel',
            testChannel_Pre,
            false,
            false,
            ($core.List<$core.int> value) =>
                $0.TestChannelRequest.fromBuffer(value),
            ($0.TestChannelResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.GetOutputRootsRequest,
            $0.GetOutputRootsResponse>(
        'GetOutputRoots',
        getOutputRoots_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.GetOutputRootsRequest.fromBuffer(value),
        ($0.GetOutputRootsResponse value) => value.writeToBuffer()));
    $addMethod($grpc.ServiceMethod<$0.SetOutputRootsRequest,
            $0.SetOutputRootsResponse>(
        'SetOutputRoots',
        setOutputRoots_Pre,
        false,
        false,
        ($core.List<$core.int> value) =>
            $0.SetOutputRootsRequest.fromBuffer(value),
        ($0.SetOutputRootsResponse value) => value.writeToBuffer()));
  }

  $async.Future<$0.GetTaskCapabilitiesResponse> getTaskCapabilities_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetTaskCapabilitiesRequest> $request) async {
    return getTaskCapabilities($call, await $request);
  }

  $async.Future<$0.GetTaskCapabilitiesResponse> getTaskCapabilities(
      $grpc.ServiceCall call, $0.GetTaskCapabilitiesRequest request);

  $async.Future<$0.ListJobsResponse> listJobs_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ListJobsRequest> $request) async {
    return listJobs($call, await $request);
  }

  $async.Future<$0.ListJobsResponse> listJobs(
      $grpc.ServiceCall call, $0.ListJobsRequest request);

  $async.Future<$0.GetJobResponse> getJob_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.GetJobRequest> $request) async {
    return getJob($call, await $request);
  }

  $async.Future<$0.GetJobResponse> getJob(
      $grpc.ServiceCall call, $0.GetJobRequest request);

  $async.Future<$0.CreateJobResponse> createJob_Pre($grpc.ServiceCall $call,
      $async.Future<$0.CreateJobRequest> $request) async {
    return createJob($call, await $request);
  }

  $async.Future<$0.CreateJobResponse> createJob(
      $grpc.ServiceCall call, $0.CreateJobRequest request);

  $async.Future<$0.UpdateJobResponse> updateJob_Pre($grpc.ServiceCall $call,
      $async.Future<$0.UpdateJobRequest> $request) async {
    return updateJob($call, await $request);
  }

  $async.Future<$0.UpdateJobResponse> updateJob(
      $grpc.ServiceCall call, $0.UpdateJobRequest request);

  $async.Future<$0.DeleteJobResponse> deleteJob_Pre($grpc.ServiceCall $call,
      $async.Future<$0.DeleteJobRequest> $request) async {
    return deleteJob($call, await $request);
  }

  $async.Future<$0.DeleteJobResponse> deleteJob(
      $grpc.ServiceCall call, $0.DeleteJobRequest request);

  $async.Future<$0.SetJobEnabledResponse> setJobEnabled_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.SetJobEnabledRequest> $request) async {
    return setJobEnabled($call, await $request);
  }

  $async.Future<$0.SetJobEnabledResponse> setJobEnabled(
      $grpc.ServiceCall call, $0.SetJobEnabledRequest request);

  $async.Future<$0.ValidateJobResponse> validateJob_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ValidateJobRequest> $request) async {
    return validateJob($call, await $request);
  }

  $async.Future<$0.ValidateJobResponse> validateJob(
      $grpc.ServiceCall call, $0.ValidateJobRequest request);

  $async.Future<$0.PreviewScheduleResponse> previewSchedule_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.PreviewScheduleRequest> $request) async {
    return previewSchedule($call, await $request);
  }

  $async.Future<$0.PreviewScheduleResponse> previewSchedule(
      $grpc.ServiceCall call, $0.PreviewScheduleRequest request);

  $async.Future<$0.RunJobNowResponse> runJobNow_Pre($grpc.ServiceCall $call,
      $async.Future<$0.RunJobNowRequest> $request) async {
    return runJobNow($call, await $request);
  }

  $async.Future<$0.RunJobNowResponse> runJobNow(
      $grpc.ServiceCall call, $0.RunJobNowRequest request);

  $async.Future<$0.CancelRunResponse> cancelRun_Pre($grpc.ServiceCall $call,
      $async.Future<$0.CancelRunRequest> $request) async {
    return cancelRun($call, await $request);
  }

  $async.Future<$0.CancelRunResponse> cancelRun(
      $grpc.ServiceCall call, $0.CancelRunRequest request);

  $async.Future<$0.ListRunsResponse> listRuns_Pre($grpc.ServiceCall $call,
      $async.Future<$0.ListRunsRequest> $request) async {
    return listRuns($call, await $request);
  }

  $async.Future<$0.ListRunsResponse> listRuns(
      $grpc.ServiceCall call, $0.ListRunsRequest request);

  $async.Future<$0.GetRunResponse> getRun_Pre(
      $grpc.ServiceCall $call, $async.Future<$0.GetRunRequest> $request) async {
    return getRun($call, await $request);
  }

  $async.Future<$0.GetRunResponse> getRun(
      $grpc.ServiceCall call, $0.GetRunRequest request);

  $async.Stream<$0.StreamRunLogsResponse> streamRunLogs_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.StreamRunLogsRequest> $request) async* {
    yield* streamRunLogs($call, await $request);
  }

  $async.Stream<$0.StreamRunLogsResponse> streamRunLogs(
      $grpc.ServiceCall call, $0.StreamRunLogsRequest request);

  $async.Stream<$0.WatchTasksResponse> watchTasks_Pre($grpc.ServiceCall $call,
      $async.Future<$0.WatchTasksRequest> $request) async* {
    yield* watchTasks($call, await $request);
  }

  $async.Stream<$0.WatchTasksResponse> watchTasks(
      $grpc.ServiceCall call, $0.WatchTasksRequest request);

  $async.Future<$0.PruneRunsResponse> pruneRuns_Pre($grpc.ServiceCall $call,
      $async.Future<$0.PruneRunsRequest> $request) async {
    return pruneRuns($call, await $request);
  }

  $async.Future<$0.PruneRunsResponse> pruneRuns(
      $grpc.ServiceCall call, $0.PruneRunsRequest request);

  $async.Future<$0.ListChannelsResponse> listChannels_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.ListChannelsRequest> $request) async {
    return listChannels($call, await $request);
  }

  $async.Future<$0.ListChannelsResponse> listChannels(
      $grpc.ServiceCall call, $0.ListChannelsRequest request);

  $async.Future<$0.SaveChannelResponse> saveChannel_Pre($grpc.ServiceCall $call,
      $async.Future<$0.SaveChannelRequest> $request) async {
    return saveChannel($call, await $request);
  }

  $async.Future<$0.SaveChannelResponse> saveChannel(
      $grpc.ServiceCall call, $0.SaveChannelRequest request);

  $async.Future<$0.DeleteChannelResponse> deleteChannel_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.DeleteChannelRequest> $request) async {
    return deleteChannel($call, await $request);
  }

  $async.Future<$0.DeleteChannelResponse> deleteChannel(
      $grpc.ServiceCall call, $0.DeleteChannelRequest request);

  $async.Future<$0.TestChannelResponse> testChannel_Pre($grpc.ServiceCall $call,
      $async.Future<$0.TestChannelRequest> $request) async {
    return testChannel($call, await $request);
  }

  $async.Future<$0.TestChannelResponse> testChannel(
      $grpc.ServiceCall call, $0.TestChannelRequest request);

  $async.Future<$0.GetOutputRootsResponse> getOutputRoots_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.GetOutputRootsRequest> $request) async {
    return getOutputRoots($call, await $request);
  }

  $async.Future<$0.GetOutputRootsResponse> getOutputRoots(
      $grpc.ServiceCall call, $0.GetOutputRootsRequest request);

  $async.Future<$0.SetOutputRootsResponse> setOutputRoots_Pre(
      $grpc.ServiceCall $call,
      $async.Future<$0.SetOutputRootsRequest> $request) async {
    return setOutputRoots($call, await $request);
  }

  $async.Future<$0.SetOutputRootsResponse> setOutputRoots(
      $grpc.ServiceCall call, $0.SetOutputRootsRequest request);
}
