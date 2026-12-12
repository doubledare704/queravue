// First half of Gate 2; driven by `make test-e2e-sync`. Creates scratch
// connections, a webhook channel and one SYNC job per engine through the app
// against the background agent, then exits (the agent keeps the jobs running).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/features/compare/domain/data_compare_models.dart';
import 'package:queravue/features/tasks/data/job_editor_repository.dart';
import 'package:queravue/features/tasks/domain/job_draft.dart';
import 'package:queravue/features/tasks/domain/sync_models.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

import 'support/iter16_e2e.dart';

const retainedBytesLimit = 64 * 1024 * 1024;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'creates the PostgreSQL and MongoDB sync jobs on the agent',
    timeout: const Timeout(Duration(minutes: 5)),
    (tester) async {
      final container = await bootApp(tester);
      final editor = container.read(jobEditorRepositoryProvider);

      final pgSource = await createPostgres(
        tester,
        container,
        'e2e sync pg source',
        'qv_sync_src',
        port: '5434',
      );
      final pgTarget = await createPostgres(
        tester,
        container,
        'e2e sync pg target',
        'qv_sync_tgt',
        port: '5434',
      );
      final mongoSource = await createMongo(
        tester,
        container,
        'e2e sync mongo source',
        'qv_sync_src',
      );
      final mongoTarget = await createMongo(
        tester,
        container,
        'e2e sync mongo target',
        'qv_sync_tgt',
      );

      final channel = await real(
        tester,
        () => editor.saveChannel(
          const ChannelModel(
            id: '',
            name: 'e2e sync webhook',
            type: ChannelType.webhook,
          ),
          ChannelSecretsInput(
            url: requiredEnv('QV_E2E_WEBHOOK'),
            signingSecret: 'e2e-signing-secret',
          ),
        ),
      );
      expect(channel.error, isNull, reason: '${channel.error?.message}');

      Future<String> saveJob(
        String name,
        String sourceId,
        String targetId,
        List<TablePairConfig> tables,
      ) async {
        final saved = await real(
          tester,
          () => editor.saveJob(
            JobDraft(
              name: name,
              kind: JobKind.sync,
              sync: SyncDraft(
                sourceConnectionId: sourceId,
                targetConnectionId: targetId,
                tables: tables,
                retainedBytesLimit: retainedBytesLimit,
                replayDeletes: true,
                allowUnboundedWal: true,
              ),
              notify: [
                NotifyRuleDraft(
                  channelId: channel.value!.id,
                  events: NotifyEvent.values.toSet(),
                ),
              ],
            ),
            confirmed: true,
          ),
        );
        expect(saved.error, isNull, reason: '${saved.error?.message}');
        return saved.value!.id;
      }

      TablePairConfig pair(
        String table, {
        String schema = '',
        String key = 'id',
      }) => TablePairConfig(
        source: TableRefModel(schema: schema, table: table),
        target: TableRefModel(schema: schema, table: table),
        keyColumns: [key],
      );

      final pgJob = await saveJob(
        'e2e sync postgres',
        pgSource.id,
        pgTarget.id,
        [pair('items', schema: 'public'), pair('scratch', schema: 'public')],
      );
      final mongoJob = await saveJob(
        'e2e sync mongodb',
        mongoSource.id,
        mongoTarget.id,
        [pair('items', key: '_id'), pair('scratch', key: '_id')],
      );

      File('${requiredEnv('QV_E2E_DIR')}/jobs.json').writeAsStringSync(
        jsonEncode({
          'postgres': pgJob,
          'mongodb': mongoJob,
          'connections': [
            pgSource.id,
            pgTarget.id,
            mongoSource.id,
            mongoTarget.id,
          ],
          'channel': channel.value!.id,
        }),
      );
    },
  );
}
