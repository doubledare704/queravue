// Second half of Gate 2; driven by `make test-e2e-sync`. After the agent was
// killed and restarted under load: both jobs report streaming within the
// retained-WAL limit, their run history and logs carry no row values, then
// the jobs and the scratch connections are deleted.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/tasks/data/job_editor_repository.dart';
import 'package:queravue/features/tasks/data/sync_repository.dart';
import 'package:queravue/features/tasks/data/task_repository.dart';
import 'package:queravue/features/tasks/domain/sync_models.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

import 'support/iter16_e2e.dart';

const _logWindow = Duration(seconds: 5);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'sync jobs stream within the limit, history is clean, jobs are deleted',
    timeout: const Timeout(Duration(minutes: 5)),
    (tester) async {
      final jobs = jsonDecode(
        File('${requiredEnv('QV_E2E_DIR')}/jobs.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final canary = requiredEnv('QV_CANARY');
      final container = await bootApp(tester);
      final tasks = container.read(taskRepositoryProvider);
      final sync = container.read(syncRepositoryProvider);

      for (final engine in ['postgres', 'mongodb']) {
        final jobId = jobs[engine] as String;
        final status = await real(tester, () => sync.watchStatus(jobId).first);
        expect(
          status.phase,
          SyncPhaseModel.streaming,
          reason: '$engine ${status.error}',
        );
        expect(
          status.retainedBytes,
          lessThan(64 * 1024 * 1024),
          reason: '$engine retained bytes',
        );

        final page = await real(tester, () => tasks.listRuns(jobId: jobId));
        final text = StringBuffer();
        for (final run in page.value!.runs) {
          final detail = (await real(
            tester,
            () => tasks.getRun(run.id),
          )).value!;
          text
            ..writeln(detail.reason)
            ..writeln(detail.error?.message)
            ..writeln(detail.summary.outputPath);
          for (final d in detail.deliveries) {
            text.writeln('${d.channelName} ${d.status}');
          }
          await real(tester, () async {
            await for (final event
                in tasks
                    .streamRunLogs(run.id)
                    .timeout(_logWindow, onTimeout: (sink) => sink.close())) {
              if (event is LogLineEvent) text.writeln(event.message);
            }
          });
        }
        expect(
          text.toString(),
          isNot(contains(canary)),
          reason: '$engine run history or logs',
        );
      }

      // A job event the webhook must deliver before anything is deleted.
      final disabled = await real(
        tester,
        () => tasks.setJobEnabled(jobs['postgres'] as String, enabled: false),
      );
      expect(disabled.error, isNull, reason: '${disabled.error?.message}');
      await handshake(tester, 'delivered');

      for (final engine in ['postgres', 'mongodb']) {
        final failure = await real(
          tester,
          () => tasks.deleteJob(jobs[engine] as String),
        );
        expect(failure, isNull, reason: '$failure');
      }
      await real(
        tester,
        () => container
            .read(jobEditorRepositoryProvider)
            .deleteChannel(jobs['channel'] as String),
      );
      for (final id in jobs['connections'] as List<dynamic>) {
        await real(
          tester,
          () => container
              .read(connectionsRepositoryProvider)
              .delete(id as String),
        );
      }
      File('${requiredEnv('QV_E2E_DIR')}/deleted').writeAsStringSync('');
    },
  );
}
