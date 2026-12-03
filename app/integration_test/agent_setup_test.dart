// First half of the Iteration 15 exit test; driven by `make test-e2e-agent`.
// Saves a connection, a webhook channel and a one-shot CSV export job through
// the real app against a running background agent, then waits to be killed.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/app.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/features/tasks/data/job_editor_repository.dart';
import 'package:queravue/features/tasks/domain/job_draft.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

const _rowCount = 10000;
const _fireDelay = Duration(seconds: 20);

String _required(String key) {
  final value = Platform.environment[key];
  if (value == null || value.isEmpty) {
    fail('$key is not set; run make test-e2e-agent');
  }
  return value;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'schedules a CSV export and webhook, then waits to be killed',
    timeout: const Timeout(Duration(minutes: 3)),
    (tester) async {
      final database = _required('QUERAVUE_E2E_DB');
      final webhookUrl = _required('QUERAVUE_E2E_WEBHOOK');
      final readyFile = File(_required('QUERAVUE_E2E_READY'));

      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const QueravueApp(),
        ),
      );
      await _pumpUntil(
        tester,
        'core connected',
        () => container.read(coreStatusProvider) is CoreConnected,
      );

      final connections = container.read(connectionsRepositoryProvider);
      final connection = await connections.create(
        ConnectionProfile(
          name: 'e2e agent sqlite',
          engineId: 'sqlite',
          params: {'path': database, 'create_if_missing': 'true'},
        ),
      );
      final session = await tester.runAsync(
        () => container
            .read(connectionSessionProvider(connection.id).notifier)
            .connect(),
      );
      expect(session, isNotNull);
      final queries = container.read(queryRepositoryProvider);
      Future<void> run(String sql) async {
        final events = await tester.runAsync(
          () => queries
              .execute(ExecuteRequest(sessionId: session!.id, text: sql))
              .toList(),
        );
        expect(events!.whereType<ErrorEvent>(), isEmpty, reason: sql);
      }

      await run('CREATE TABLE e2e_items (id INTEGER PRIMARY KEY, name TEXT)');
      await run(
        'WITH RECURSIVE n(i) AS (SELECT 1 UNION ALL SELECT i + 1 FROM n WHERE i < $_rowCount) '
        "INSERT INTO e2e_items SELECT i, 'row-' || i FROM n",
      );

      final editor = container.read(jobEditorRepositoryProvider);
      final channel = await tester.runAsync(
        () => editor.saveChannel(
          const ChannelModel(
            id: '',
            name: 'e2e webhook',
            type: ChannelType.webhook,
          ),
          ChannelSecretsInput(
            url: webhookUrl,
            signingSecret: 'e2e-signing-secret',
          ),
        ),
      );
      expect(channel!.error, isNull, reason: '${channel.error?.message}');

      final saved = await tester.runAsync(
        () => editor.saveJob(
          JobDraft(
            name: 'e2e export',
            connectionId: connection.id,
            kind: JobKind.export,
            export: const ExportDraft(
              source: TableSourceDraft(table: TableRef(table: 'e2e_items')),
              outputRootId: 'e2e',
            ),
            triggers: [
              TriggerModel(
                id: 'once',
                enabled: true,
                kind: TriggerKind.once,
                at: DateTime.now().add(_fireDelay),
              ),
            ],
            notify: [
              NotifyRuleDraft(
                channelId: channel.value!.id,
                events: const {NotifyEvent.success},
              ),
            ],
          ),
        ),
      );
      expect(saved!.error, isNull, reason: '${saved.error?.message}');

      readyFile.writeAsStringSync(
        jsonEncode({'uiPid': pid, 'jobId': saved.value!.id, 'rows': _rowCount}),
      );
      await _pumpUntil(
        tester,
        'the orchestrator to kill this process',
        () => false,
        timeout: const Duration(minutes: 2),
      );
    },
  );
}

Future<void> _pumpUntil(
  WidgetTester tester,
  String what,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 100));
    if (done()) return;
  }
  fail('timed out waiting for $what');
}
