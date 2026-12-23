import 'package:material_ui/material_ui.dart';
import 'package:queravue/core_client/agent_cli.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/editor/domain/query_models.dart'
    show ColumnKind;
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/features/transfer/domain/transfer_models.dart';
import 'package:queravue/features/tasks/application/job_editor_controller.dart';
import 'package:queravue/features/tasks/domain/job_draft.dart';
import 'package:queravue/features/tasks/domain/schedule_presets.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';
import 'package:queravue/features/tasks/presentation/channels_dialog.dart';

import '../../support/fake_job_editor.dart';
import '../../support/fake_task_manager.dart';

void main() {
  late JobEditorHarness h;

  setUp(() => h = JobEditorHarness());

  JobEditorRequest scriptRequest() => const JobEditorRequest(
    prefill: JobDraft(
      name: 'Nightly',
      connectionId: 'c2',
      script: ScriptDraft(inlineText: 'SELECT 1'),
    ),
  );

  testWidgets(
    'a script job shows its source, writes switch and classification',
    (tester) async {
      h.editor.validation = const JobValidationModel(
        effects: ['3 read-only statements'],
      );
      await h.pumpEditor(tester, request: scriptRequest());

      expect(find.byKey(const Key('script-text')), findsOneWidget);
      expect(find.byKey(const Key('script-allow-writes')), findsOneWidget);
      expect(find.text('• 3 read-only statements'), findsOneWidget);
      expect(find.byKey(const Key('export-root')), findsNothing);

      await tester.tap(find.text('Workspace file'));
      await tester.pump();
      expect(find.byKey(const Key('script-path')), findsOneWidget);
    },
  );

  testWidgets(
    'an export job shows the live name preview and the keep-last warning',
    (tester) async {
      await h.pumpEditor(
        tester,
        request: JobEditorRequest(
          prefill: const JobDraft(
            name: 'Orders',
            connectionId: 'c2',
            kind: JobKind.export,
            export: ExportDraft(
              nameTemplate: '{job}-{date}.{ext}',
              format: TransferFormat.json,
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('export-root')), findsOneWidget);
      expect(find.textContaining('Preview: Orders-'), findsOneWidget);
      expect(find.textContaining('.json'), findsWidgets);
      expect(find.textContaining('Older files this job wrote'), findsNothing);

      await tester.enterText(find.byKey(const Key('export-keep')), '5');
      await tester.pump();
      expect(find.textContaining('keeping 5'), findsOneWidget);
    },
  );

  testWidgets('an import job shows the no-retry notice and the new table DDL', (
    tester,
  ) async {
    h.editor.validation = const JobValidationModel(
      newTableDdl: 'CREATE TABLE orders (id bigint)',
    );
    await h.pumpEditor(
      tester,
      request: JobEditorRequest(
        prefill: JobDraft(
          name: 'Import orders',
          connectionId: 'c2',
          kind: JobKind.import,
          import: ImportDraft(
            path: 'orders.csv',
            target: NewTableTarget(
              const TableRef(schema: 'public', table: 'orders'),
              const [
                NewTableColumn(
                  name: 'id',
                  typeName: 'bigint',
                  kind: ColumnKind.integer,
                  nullable: false,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.textContaining('not retried by default'), findsOneWidget);
    expect(find.byKey(const Key('import-job-ddl')), findsOneWidget);
    expect(find.text('CREATE TABLE orders (id bigint)'), findsOneWidget);
    expect(find.byKey(const Key('import-path')), findsOneWidget);
  });

  testWidgets('kinds core does not offer are not selectable', (tester) async {
    h.editor.capabilitiesValue = const TaskCapabilitiesModel(
      jobKinds: [JobKind.script, JobKind.export],
      suggestedTimeZone: 'UTC',
    );
    await h.pumpEditor(tester);

    expect(find.text('Script'), findsWidgets);
    expect(find.text('Export'), findsWidgets);
    expect(
      find.descendant(
        of: find.byKey(const Key('job-kind')),
        matching: find.text('Import'),
      ),
      findsNothing,
    );
  });

  testWidgets('the schedule preview shows UTC offsets so DST is visible', (
    tester,
  ) async {
    await h.pumpEditor(tester, request: scriptRequest());

    expect(find.byKey(const Key('schedule-preview')), findsOneWidget);
    expect(find.text('2027-03-28 01:00 EET'), findsOneWidget);
    expect(find.text('UTC+02:00'), findsOneWidget);
    expect(find.text('2027-03-29 02:00 EEST'), findsOneWidget);
    expect(find.text('UTC+03:00'), findsOneWidget);
  });

  testWidgets('a schedule error from core is shown under the triggers', (
    tester,
  ) async {
    h.editor.preview = const SchedulePreviewModel(
      error: TaskFailure(
        kind: TaskFailureKind.invalid,
        code: 'INVALID',
        message: 'unknown time zone "Mars/Base"',
      ),
    );
    await h.pumpEditor(tester, request: scriptRequest());
    expect(find.text('unknown time zone "Mars/Base"'), findsOneWidget);
    expect(find.byKey(const Key('schedule-preview')), findsNothing);
  });

  testWidgets('a preset fills the cron field and revalidates', (tester) async {
    await h.pumpEditor(tester, request: scriptRequest());
    h.editor.previewed.clear();

    await tester.ensureVisible(
      find.byKey(Key('preset-${schedulePresets[2].expression}')),
    );
    await tester.tap(
      find.byKey(Key('preset-${schedulePresets[2].expression}')),
    );
    await h.settle(tester);

    expect(find.widgetWithText(TextField, '0 9 * * 1-5'), findsOneWidget);
    expect(h.editor.previewed.last.single.expression, '0 9 * * 1-5');
  });

  testWidgets(
    'without the agent the editor says the job runs only while open',
    (tester) async {
      await h.pumpEditor(tester, request: scriptRequest());
      expect(
        find.text('This job runs only while Queravue is open.'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('job-enable-agent')));
      await h.settle(tester);
      expect(h.tasks.agent.calls, contains('install'));
      expect(find.byKey(const Key('job-agent-banner')), findsNothing);
    },
  );

  testWidgets('a refused agent install shows why', (tester) async {
    h.tasks.agent.installFailure = AgentCliException('move Queravue');
    await h.pumpEditor(tester, request: scriptRequest());

    await tester.tap(find.byKey(const Key('job-enable-agent')));
    await h.settle(tester);

    expect(find.textContaining('move Queravue'), findsOneWidget);
    expect(find.textContaining('AgentCliException'), findsNothing);
  });

  testWidgets('save is blocked with a reason until the job is complete', (
    tester,
  ) async {
    await h.pumpEditor(tester);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('job-editor-save')))
          .onPressed,
      isNull,
    );
    expect(find.byKey(const Key('job-editor-problem')), findsOneWidget);
  });

  testWidgets(
    'a production job asks for confirmation listing what will run, then retries confirmed',
    (tester) async {
      h.editor.validation = const JobValidationModel(
        effects: ['2 write statements'],
        needsConfirmation: true,
      );
      h.editor.saveFailureUnlessConfirmed = productionConfirmation;
      JobSaved? result;
      await h.pumpLauncher(
        tester,
        scriptRequest(),
        onResult: (saved) => result = saved,
      );

      await tester.tap(find.byKey(const Key('job-editor-save')));
      await h.settle(tester);
      expect(find.byKey(const Key('job-confirm-dialog')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('job-confirm-dialog')),
          matching: find.text('• 2 write statements'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('confirm-accept')));
      await h.settle(tester);
      await tester.pumpAndSettle();
      expect(h.editor.saves.map((s) => s.confirmed), [false, true]);
      expect(result?.job.id, 'job-1');
      expect(find.byKey(const Key('job-editor')), findsNothing);
    },
  );

  testWidgets('declining the confirmation saves nothing', (tester) async {
    h.editor.saveFailureUnlessConfirmed = productionConfirmation;
    await h.pumpLauncher(tester, scriptRequest());
    await tester.tap(find.byKey(const Key('job-editor-save')));
    await h.settle(tester);
    await tester.tap(find.byKey(const Key('confirm-cancel')));
    await h.settle(tester);
    expect(h.editor.saves, hasLength(1));
    expect(find.byKey(const Key('job-editor')), findsOneWidget);
  });

  testWidgets('a conflict says the job changed elsewhere', (tester) async {
    h.editor.saveFailure = const TaskFailure(
      kind: TaskFailureKind.conflict,
      code: 'CONFLICT',
      message: 'version',
    );
    await h.pumpLauncher(tester, scriptRequest());
    await tester.tap(find.byKey(const Key('job-editor-save')));
    await h.settle(tester);
    expect(find.textContaining('changed elsewhere'), findsOneWidget);
  });

  testWidgets('notification rules toggle events per channel', (tester) async {
    await h.pumpEditor(tester, request: scriptRequest());
    final success = find.byKey(const Key('notify-slack-success'));
    await tester.ensureVisible(success);
    await tester.tap(success);
    await tester.pump();
    expect(tester.widget<FilterChip>(success).selected, isTrue);
    expect(
      tester
          .widget<FilterChip>(find.byKey(const Key('notify-desk-failure')))
          .selected,
      isTrue,
    );
  });

  testWidgets('the channels page adds, tests and deletes channels', (
    tester,
  ) async {
    await h.pumpEditor(tester, request: scriptRequest());
    final open = find.byKey(const Key('manage-channels'));
    await tester.ensureVisible(open);
    await tester.tap(open);
    await h.settle(tester);
    expect(find.byKey(const Key('channels-dialog')), findsOneWidget);
    expect(find.text('ops-slack'), findsWidgets);

    await tester.tap(find.byKey(const Key('channel-test-slack')));
    await h.settle(tester);
    expect(h.editor.tested, ['slack']);
    expect(find.text('Sample delivered'), findsOneWidget);

    await tester.tap(find.byKey(const Key('channel-add')));
    await h.settle(tester);
    await tester.enterText(find.byKey(const Key('channel-name')), 'ci hook');
    await tester.pump();
    await tester.tap(find.byKey(const Key('channel-save')));
    await h.settle(tester);
    expect(h.editor.savedChannels.single.channel.name, 'ci hook');

    await tester.tap(find.byKey(const Key('channel-delete-slack')));
    await h.settle(tester);
    expect(h.editor.deletedChannels, ['slack']);
  });

  test('channel labels', () {
    expect(channelTypeLabel(ChannelType.slack), 'Slack');
  });
}
