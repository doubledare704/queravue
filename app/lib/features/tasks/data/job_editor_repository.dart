import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/tasks.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/tasks.pbenum.dart' as pbenum;
import '../../../core_client/gen/queravue/v1/tasks.pbgrpc.dart'
    show TaskServiceClient;
import '../domain/job_draft.dart';
import '../domain/task_models.dart';
import 'job_draft_mapper.dart';
import 'task_repository.dart' show failureFromProto;

abstract interface class JobEditorRepository {
  Future<TaskResult<TaskCapabilitiesModel>> capabilities();

  Future<TaskResult<JobDraft>> getJob(String jobId);

  Future<TaskResult<JobDraft>> saveJob(
    JobDraft draft, {
    bool confirmed = false,
  });

  Future<TaskResult<JobValidationModel>> validate(JobDraft draft);

  Future<TaskResult<SchedulePreviewModel>> previewSchedule(
    List<TriggerModel> triggers, {
    int count = 5,
    DateTime? from,
  });

  Future<TaskResult<List<ChannelModel>>> listChannels();

  Future<TaskResult<ChannelModel>> saveChannel(
    ChannelModel channel,
    ChannelSecretsInput secrets,
  );

  Future<TaskFailure?> deleteChannel(String channelId);

  Future<TaskResult<bool>> testChannel(String channelId);

  Future<TaskResult<List<OutputRootModel>>> outputRoots();
}

final jobEditorRepositoryProvider = Provider<JobEditorRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcJobEditorRepository(() => supervisor.connection);
});

class GrpcJobEditorRepository implements JobEditorRepository {
  GrpcJobEditorRepository(this._connection);

  final CoreConnection? Function() _connection;

  static final _options = CallOptions(timeout: const Duration(seconds: 15));

  TaskServiceClient get _client =>
      (_connection() ?? (throw StateError('Core is not connected')))
          .taskService;

  @override
  Future<TaskResult<TaskCapabilitiesModel>> capabilities() => _guard(() async {
    final r = await _client.getTaskCapabilities(
      pb.GetTaskCapabilitiesRequest(),
      options: _options,
    );
    return TaskResult.ok(
      TaskCapabilitiesModel(
        jobKinds: [
          for (final k in r.jobKinds)
            switch (k) {
              pbenum.JobKind.JOB_KIND_SCRIPT => JobKind.script,
              pbenum.JobKind.JOB_KIND_EXPORT => JobKind.export,
              pbenum.JobKind.JOB_KIND_IMPORT => JobKind.import,
              pbenum.JobKind.JOB_KIND_SYNC => JobKind.sync,
              _ => null,
            },
        ].nonNulls.toList(),
        channelTypes: [for (final k in r.channelKinds) channelTypeFromProto(k)],
        suggestedTimeZone: r.suggestedTimeZone,
        maxTriggers: r.limits.maxTriggers == 0 ? 8 : r.limits.maxTriggers,
        minIntervalSeconds: r.limits.minIntervalSeconds == 0
            ? 60
            : r.limits.minIntervalSeconds,
      ),
    );
  });

  @override
  Future<TaskResult<JobDraft>> getJob(String jobId) => _guard(() async {
    final r = await _client.getJob(
      pb.GetJobRequest(jobId: jobId),
      options: _options,
    );
    return TaskResult.ok(draftFromProto(r.job));
  });

  @override
  Future<TaskResult<JobDraft>> saveJob(
    JobDraft draft, {
    bool confirmed = false,
  }) => _guard(() async {
    final job = draftToProto(draft);
    if (draft.isNew) {
      final r = await _client.createJob(
        pb.CreateJobRequest(job: job, confirmed: confirmed),
        options: _options,
      );
      return r.hasError()
          ? TaskResult.failed(failureFromProto(r.error))
          : TaskResult.ok(draftFromProto(r.job));
    }
    final r = await _client.updateJob(
      pb.UpdateJobRequest(
        job: job,
        expectedVersion: Int64(draft.version),
        confirmed: confirmed,
      ),
      options: _options,
    );
    return r.hasError()
        ? TaskResult.failed(failureFromProto(r.error))
        : TaskResult.ok(draftFromProto(r.job));
  });

  @override
  Future<TaskResult<JobValidationModel>> validate(JobDraft draft) =>
      _guard(() async {
        final r = await _client.validateJob(
          pb.ValidateJobRequest(job: draftToProto(draft)),
          options: _options,
        );
        return TaskResult.ok(validationFromProto(r, failureFromProto));
      });

  @override
  Future<TaskResult<SchedulePreviewModel>> previewSchedule(
    List<TriggerModel> triggers, {
    int count = 5,
    DateTime? from,
  }) => _guard(() async {
    final r = await _client.previewSchedule(
      pb.PreviewScheduleRequest(
        triggers: [for (final t in triggers) triggerToProto(t)],
        count: count,
        from: from == null ? null : Timestamp.fromDateTime(from.toUtc()),
      ),
      options: _options,
    );
    return TaskResult.ok(
      SchedulePreviewModel(
        fires: [
          for (final f in r.fires)
            ScheduleFireModel(
              triggerId: f.triggerId,
              at: f.at.toDateTime(),
              utcOffsetSeconds: f.utcOffsetSeconds,
              localText: f.localText,
            ),
        ],
        error: r.hasError() ? failureFromProto(r.error) : null,
        errorPosition: r.errorPosition,
      ),
    );
  });

  @override
  Future<TaskResult<List<ChannelModel>>> listChannels() => _guard(() async {
    final r = await _client.listChannels(
      pb.ListChannelsRequest(),
      options: _options,
    );
    return TaskResult.ok([for (final c in r.channels) channelFromProto(c)]);
  });

  @override
  Future<TaskResult<ChannelModel>> saveChannel(
    ChannelModel channel,
    ChannelSecretsInput secrets,
  ) => _guard(() async {
    final r = await _client.saveChannel(
      pb.SaveChannelRequest(
        channel: pb.Channel(
          id: channel.id,
          name: channel.name.trim(),
          kind: channelTypeToProto(channel.type),
          includeErrorMessage: channel.includeErrorMessage,
        ),
        secrets: pb.ChannelSecrets(
          url: secrets.url,
          signingSecret: secrets.signingSecret,
          clear_4: secrets.clear,
        ),
      ),
      options: _options,
    );
    return r.hasError()
        ? TaskResult.failed(failureFromProto(r.error))
        : TaskResult.ok(channelFromProto(r.channel));
  });

  @override
  Future<TaskFailure?> deleteChannel(String channelId) async {
    try {
      await _client.deleteChannel(
        pb.DeleteChannelRequest(channelId: channelId),
        options: _options,
      );
      return null;
    } on GrpcError catch (e) {
      return _grpcFailure(e);
    }
  }

  @override
  Future<TaskResult<bool>> testChannel(String channelId) => _guard(() async {
    final r = await _client.testChannel(
      pb.TestChannelRequest(channelId: channelId),
      options: CallOptions(timeout: const Duration(seconds: 30)),
    );
    return r.hasError()
        ? TaskResult.failed(failureFromProto(r.error))
        : TaskResult.ok(r.delivered);
  });

  @override
  Future<TaskResult<List<OutputRootModel>>> outputRoots() => _guard(() async {
    final r = await _client.getOutputRoots(
      pb.GetOutputRootsRequest(),
      options: _options,
    );
    return TaskResult.ok([
      for (final root in r.roots)
        OutputRootModel(id: root.id, name: root.name, path: root.path),
    ]);
  });

  Future<TaskResult<T>> _guard<T>(Future<TaskResult<T>> Function() call) async {
    try {
      return await call();
    } on GrpcError catch (e) {
      return TaskResult.failed(_grpcFailure(e));
    }
  }

  static TaskFailure _grpcFailure(GrpcError e) => TaskFailure(
    kind: e.code == StatusCode.failedPrecondition
        ? TaskFailureKind.unsupported
        : TaskFailureKind.other,
    code: e.codeName,
    message: e.message ?? e.codeName,
  );
}
