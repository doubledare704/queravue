import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';
import 'package:queravue/features/compare/domain/data_compare_models.dart';
import 'package:queravue/features/tasks/application/job_editor_controller.dart';
import 'package:queravue/features/tasks/data/job_editor_repository.dart';
import 'package:queravue/features/tasks/data/sync_repository.dart';
import 'package:queravue/features/tasks/domain/job_draft.dart';
import 'package:queravue/features/tasks/domain/sync_models.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

import '../../support/fake_compare.dart' show FakeCompareRepository;
import '../../support/fake_job_editor.dart';
import '../../support/fake_sync.dart';
import '../../support/fake_task_manager.dart';

const _syncCaps = {'tasks', 'agent', 'sync_pg'};

const _pair = TablePairConfig(
  source: TableRefModel(schema: 'public', table: 'orders'),
  target: TableRefModel(schema: 'public', table: 'orders'),
);

const _prefill = JobEditorRequest(
  prefill: JobDraft(
    name: 'Orders sync',
    kind: JobKind.sync,
    connectionId: 'c2',
    sync: SyncDraft(
      sourceConnectionId: 'c2',
      targetConnectionId: 'c1',
      tables: [_pair],
    ),
  ),
);

const _walFailure = PreflightCheckModel(
  name: 'wal_level',
  severity: PreflightSeverityModel.failed,
  message: 'wal_level is replica',
  fix: 'Set wal_level=logical and restart the server.',
);

void main() {
  testWidgets('sync is not offered without sync_pg or sync_mongo', (
    tester,
  ) async {
    await JobEditorHarness().pumpEditor(tester);
    expect(find.text('Sync'), findsNothing);
  });

  testWidgets('sync is offered with sync_pg', (tester) async {
    await JobEditorHarness(capabilities: _syncCaps).pumpEditor(tester);
    expect(find.text('Sync'), findsOneWidget);
  });

  testWidgets('sync is offered with sync_mongo', (tester) async {
    await JobEditorHarness(capabilities: const {'tasks', 'agent', 'sync_mongo'})
        .pumpEditor(tester);
    expect(find.text('Sync'), findsOneWidget);
  });

  testWidgets('match tables fills the list from the compare proposal', (
    tester,
  ) async {
    final h = JobEditorHarness(
      capabilities: _syncCaps,
      compare: FakeCompareRepository(proposedPairs: [_pair]),
    );
    await h.pumpEditor(
      tester,
      request: const JobEditorRequest(
        prefill: JobDraft(
          name: 'S',
          kind: JobKind.sync,
          sync: SyncDraft(sourceConnectionId: 'c2', targetConnectionId: 'c1'),
        ),
      ),
    );
    expect(h.compare.proposeCalls, isEmpty);
    await tester.ensureVisible(find.byKey(const Key('sync-load-tables')));
    await tester.tap(find.byKey(const Key('sync-load-tables')));
    await tester.pumpAndSettle();
    expect(h.compare.proposeCalls.single.$1.connectionId, 'c2');
    expect(find.text('public.orders → public.orders'), findsOneWidget);
  });

  testWidgets(
    'save waits for a preflight; failures show fixes and need accepting',
    (tester) async {
      final h = JobEditorHarness(capabilities: _syncCaps);
      h.sync.preflightResult = const PreflightModel(
        checks: [
          PreflightCheckModel(
            name: 'replica_identity',
            severity: PreflightSeverityModel.ok,
            message: 'orders has a primary key',
          ),
          _walFailure,
        ],
        willCreate: ['publication queravue_job', 'slot queravue_job'],
        orphans: [OrphanSlotModel(name: 'queravue_old', retainedBytes: 2048)],
      );
      await h.pumpEditor(tester, request: _prefill);

      FilledButton save() =>
          tester.widget<FilledButton>(find.byKey(const Key('job-editor-save')));
      expect(save().onPressed, isNull);
      expect(find.text('Run the preflight before saving.'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('sync-run-preflight')));
      await tester.tap(find.byKey(const Key('sync-run-preflight')));
      await tester.pumpAndSettle();

      expect(h.sync.preflights.single.spec.tables, [_pair]);
      expect(find.text('wal_level is replica'), findsOneWidget);
      expect(
        find.text('Fix: Set wal_level=logical and restart the server.'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('sync-fix-replica_identity')), findsNothing);
      expect(find.text('• slot queravue_job'), findsOneWidget);
      expect(find.text('• queravue_old (2.0 KiB retained)'), findsOneWidget);
      expect(save().onPressed, isNull);

      await tester.ensureVisible(find.byKey(const Key('sync-accept-failures')));
      await tester.tap(find.byKey(const Key('sync-accept-failures')));
      await tester.pumpAndSettle();
      expect(save().onPressed, isNotNull);

      await tester.tap(find.byKey(const Key('job-editor-save')));
      await tester.pumpAndSettle();
      final saved = h.editor.saves.single.draft;
      expect(saved.kind, JobKind.sync);
      expect(saved.sync.targetConnectionId, 'c1');
    },
  );

  testWidgets(
    'a passing preflight enables save; editing the spec invalidates it',
    (tester) async {
      final h = JobEditorHarness(capabilities: _syncCaps);
      h.sync.preflightResult = const PreflightModel(
        checks: [
          PreflightCheckModel(
            name: 'wal_level',
            severity: PreflightSeverityModel.warning,
            message: 'no max_slot_wal_keep_size',
            fix: 'Set max_slot_wal_keep_size.',
          ),
        ],
      );
      await h.pumpEditor(tester, request: _prefill);
      await tester.ensureVisible(find.byKey(const Key('sync-run-preflight')));
      await tester.tap(find.byKey(const Key('sync-run-preflight')));
      await tester.pumpAndSettle();
      FilledButton save() =>
          tester.widget<FilledButton>(find.byKey(const Key('job-editor-save')));
      expect(save().onPressed, isNotNull);

      await tester.ensureVisible(find.byKey(const Key('sync-replay-deletes')));
      await tester.tap(find.byKey(const Key('sync-replay-deletes')));
      await tester.pumpAndSettle();
      expect(save().onPressed, isNull);
      expect(find.byKey(const Key('sync-preflight-stale')), findsOneWidget);
    },
  );

  testWidgets('a core error from the preflight is shown and blocks saving', (
    tester,
  ) async {
    final h = JobEditorHarness(capabilities: _syncCaps);
    h.sync.preflightResult = const PreflightModel(
      error: CompareFailure(
        CompareErrorKind.preflightFailed,
        'The source is unreachable',
      ),
    );
    await h.pumpEditor(tester, request: _prefill);
    await tester.ensureVisible(find.byKey(const Key('sync-run-preflight')));
    await tester.tap(find.byKey(const Key('sync-run-preflight')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sync-preflight-failure')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('job-editor-save')))
          .onPressed,
      isNull,
    );
  });

  group('task manager', () {
    late TaskHarness h;
    late FakeSyncRepository sync;

    setUp(() {
      h = TaskHarness();
      sync = FakeSyncRepository();
    });

    Future<void> openSyncJob(
      WidgetTester tester, {
      Set<String> capabilities = const {'tasks', 'agent', 'sync_pg'},
    }) async {
      await h.pump(
        tester,
        capabilities: capabilities,
        extraOverrides: [
          syncRepositoryProvider.overrideWithValue(sync),
          jobEditorRepositoryProvider.overrideWithValue(
            FakeJobEditorRepository()
              ..stored = const JobDraft(id: 'abc-1', kind: JobKind.sync),
          ),
        ],
      );
      await h.emitSnapshot(
        tester,
        jobs: [fakeJob('abc-1', name: 'Orders sync', kind: JobKind.sync)],
      );
      await tester.tap(find.byKey(const Key('job-abc-1')));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('the status panel streams state, rate, lag and WAL', (
      tester,
    ) async {
      await openSyncJob(tester);
      expect(find.byKey(const Key('sync-status-waiting')), findsOneWidget);

      sync
          .statusOf('abc-1')
          .add(
            SyncStatusModel(
              phase: SyncPhaseModel.streaming,
              changesPerSecond: 12.5,
              lagSeconds: 1.2,
              retainedBytes: 3 * 1024 * 1024,
              checkpointAt: DateTime.utc(2026, 12, 8, 10),
              skippedDeletes: 4,
            ),
          );
      await tester.pump();

      expect(find.text('Streaming'), findsOneWidget);
      expect(find.text('12.5 changes/s'), findsOneWidget);
      expect(find.text('1.2 s'), findsOneWidget);
      expect(find.text('3.0 MiB'), findsOneWidget);
      expect(find.text('4 deletes skipped'), findsOneWidget);
      expect(find.byKey(const Key('sync-status-error')), findsNothing);
    });

    testWidgets(
      'copying shows progress; needs-attention shows the typed error',
      (tester) async {
        await openSyncJob(tester);
        sync
            .statusOf('abc-1')
            .add(
              const SyncStatusModel(
                phase: SyncPhaseModel.copying,
                copiedRows: 500,
                copyTotalRows: 2000,
              ),
            );
        await tester.pump();
        expect(find.text('500 of 2000 rows'), findsOneWidget);

        sync
            .statusOf('abc-1')
            .add(
              const SyncStatusModel(
                phase: SyncPhaseModel.needsAttention,
                error: CompareFailure(
                  CompareErrorKind.unmappedColumns,
                  'Column "note" was added to orders',
                  hint: 'Run a schema diff, then re-copy.',
                ),
              ),
            );
        await tester.pump();
        expect(find.text('Needs attention'), findsOneWidget);
        final error = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const Key('sync-status-error')),
            matching: find.byType(Text),
          ),
        );
        expect(error.data, contains('The schema no longer matches'));
        expect(error.data, contains('Run a schema diff, then re-copy.'));
      },
    );

    testWidgets('no status panel without the sync capability', (tester) async {
      await openSyncJob(tester, capabilities: const {'tasks', 'agent'});
      expect(find.byKey(const Key('sync-status-panel')), findsNothing);
    });

    testWidgets(
      'delete reports the slot, confirms by name, then drops and deletes',
      (tester) async {
        await openSyncJob(tester);
        await tester.tap(find.byKey(const Key('job-delete')));
        await tester.pumpAndSettle();

        expect(sync.drops, [(jobId: 'abc-1', confirmed: false)]);
        expect(h.tasks.deleted, isEmpty);
        expect(find.textContaining('"queravue_abc_1"'), findsOneWidget);
        expect(find.textContaining('retains 2.0 GiB'), findsOneWidget);

        await tester.tap(find.byKey(const Key('confirm-accept')));
        await tester.pumpAndSettle();
        expect(sync.drops.last, (jobId: 'abc-1', confirmed: true));
        expect(h.tasks.deleted, ['abc-1']);
      },
    );

    testWidgets('cancelling the confirmation keeps the slot and the job', (
      tester,
    ) async {
      await openSyncJob(tester);
      await tester.tap(find.byKey(const Key('job-delete')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-cancel')));
      await tester.pumpAndSettle();
      expect(sync.drops, [(jobId: 'abc-1', confirmed: false)]);
      expect(h.tasks.deleted, isEmpty);
    });

    testWidgets(
      'an unreachable source offers delete anyway and warns about the slot',
      (tester) async {
        sync.confirmedDrop = const DropSlotResult(
          failure: CompareFailure(
            CompareErrorKind.preflightFailed,
            'Could not confirm removal',
          ),
        );
        await openSyncJob(tester);
        await tester.tap(find.byKey(const Key('job-delete')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('confirm-accept')));
        await tester.pumpAndSettle();

        expect(h.tasks.deleted, isEmpty);
        expect(find.text('The source cannot be reached'), findsOneWidget);
        expect(find.textContaining('stays on the source'), findsOneWidget);

        await tester.tap(find.text('Delete anyway'));
        await tester.pumpAndSettle();
        expect(h.tasks.deleted, ['abc-1']);
      },
    );

    testWidgets('drop slot for an existing job confirms and calls DropSlot', (
      tester,
    ) async {
      await openSyncJob(tester);
      await tester.tap(find.byKey(const Key('sync-drop-slot')));
      await tester.pumpAndSettle();
      expect(find.textContaining('"queravue_abc_1"'), findsOneWidget);
      await tester.tap(find.byKey(const Key('confirm-accept')));
      await tester.pumpAndSettle();
      expect(sync.drops.map((d) => d.confirmed), [false, true]);
      expect(h.tasks.deleted, isEmpty);
      expect(find.text('The slot was dropped.'), findsOneWidget);
    });
  });
}
