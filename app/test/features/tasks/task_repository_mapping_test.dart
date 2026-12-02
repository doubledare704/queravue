import 'package:fixnum/fixnum.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';
import 'package:queravue/core_client/gen/queravue/v1/tasks.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/tasks.pbenum.dart'
    as pbenum;
import 'package:queravue/features/tasks/data/task_repository.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

String _camel(String protoName, String prefix) {
  final parts = protoName.substring(prefix.length).toLowerCase().split('_');
  return parts.first +
      parts.skip(1).map((p) => p[0].toUpperCase() + p.substring(1)).join();
}

void main() {
  test('domain enums mirror the proto numbering', () {
    for (final v in pbenum.JobKind.values) {
      expect(JobKind.values[v.value].name, _camel(v.name, 'JOB_KIND_'));
    }
    for (final v in pbenum.RunStatus.values) {
      expect(RunStatus.values[v.value].name, _camel(v.name, 'RUN_STATUS_'));
    }
    for (final v in pbenum.RunTriggerKind.values) {
      expect(
        RunTriggerKind.values[v.value].name,
        _camel(v.name, 'RUN_TRIGGER_KIND_'),
      );
    }
  });

  test('maps a job with each trigger kind and a definition error', () {
    final job = jobFromProto(
      pb.Job(
        id: 'j1',
        name: 'Nightly',
        enabled: true,
        connectionId: 'c1',
        kind: pbenum.JobKind.JOB_KIND_EXPORT,
        version: Int64(3),
        triggers: [
          pb.Trigger(
            id: 't1',
            enabled: true,
            cron: pb.CronSchedule(
              expression: '0 2 * * *',
              timeZone: 'Europe/Kyiv',
            ),
          ),
          pb.Trigger(
            id: 't2',
            enabled: true,
            interval: pb.IntervalSchedule(everySeconds: 90),
          ),
          pb.Trigger(
            id: 't3',
            once: pb.OnceSchedule(at: Timestamp(seconds: Int64(1700000000))),
          ),
        ],
        definitionError: pb.TaskError(
          kind: pbenum.TaskErrorKind.TASK_ERROR_KIND_INVALID,
          message: 'bad',
        ),
      ),
    );

    expect(job.kind, JobKind.export);
    expect(job.version, 3);
    expect(job.triggers.map((t) => t.kind), [
      TriggerKind.cron,
      TriggerKind.interval,
      TriggerKind.once,
    ]);
    expect(job.triggers[0].timeZone, 'Europe/Kyiv');
    expect(job.triggers[1].everySeconds, 90);
    expect(
      job.triggers[2].at,
      DateTime.fromMillisecondsSinceEpoch(1700000000000, isUtc: true),
    );
    expect(job.isInvalid, isTrue);
    expect(job.definitionError?.kind, TaskFailureKind.invalid);
  });

  test('maps a failed run with its error and summary', () {
    final run = runFromProto(
      pb.Run(
        id: 'r1',
        jobId: 'j1',
        status: pbenum.RunStatus.RUN_STATUS_FAILED,
        triggerKind: pbenum.RunTriggerKind.RUN_TRIGGER_KIND_CATCH_UP,
        summary: pb.RunSummary(rows: Int64(10), statements: 2),
        error: pb.TaskError(
          kind: pbenum.TaskErrorKind.TASK_ERROR_KIND_SECRETS_LOCKED,
          message: 'locked',
          hint: 'unlock',
        ),
      ),
    );

    expect(run.status, RunStatus.failed);
    expect(run.triggerKind, RunTriggerKind.catchUp);
    expect(run.summary.rows, 10);
    expect(run.error?.kind, TaskFailureKind.secretsLocked);
    expect(run.error?.hint, 'unlock');
  });

  test('an unknown task error kind maps to other and keeps its code', () {
    final failure = failureFromProto(
      pb.TaskError(kind: pbenum.TaskErrorKind.TASK_ERROR_KIND_TUNNEL_LOST),
    );

    expect(failure.kind, TaskFailureKind.other);
    expect(failure.code, 'TASK_ERROR_KIND_TUNNEL_LOST');
  });
}
