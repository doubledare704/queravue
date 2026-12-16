import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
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

  testWidgets('match tables says so when nothing matches', (tester) async {
    final h = JobEditorHarness(
      capabilities: _syncCaps,
      compare: FakeCompareRepository(),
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
    await tester.ensureVisible(find.byKey(const Key('sync-load-tables')));
    await tester.tap(find.byKey(const Key('sync-load-tables')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sync-no-matches')), findsOneWidget);
    expect(find.textContaining('No tables with the same name'), findsOneWidget);
  });

  testWidgets('a schema typed for the source is sent to the proposal', (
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
    await tester.ensureVisible(find.byKey(const Key('sync-source-schema')));
    await tester.enterText(
      find.byKey(const Key('sync-source-schema')),
      'sales',
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.ensureVisible(find.byKey(const Key('sync-load-tables')));
    await tester.tap(find.byKey(const Key('sync-load-tables')));
    await tester.pumpAndSettle();
    expect(h.compare.proposeCalls.single.$1.schema, 'sales');
    expect(h.compare.proposeCalls.single.$2.schema, '');
    expect(find.text('sales.orders → public.orders'), findsOneWidget);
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

  group('orphan slots', () {
    const orphanPreflight = PreflightModel(
      orphans: [OrphanSlotModel(name: 'queravue_old', retainedBytes: 2048)],
    );

    Future<JobEditorHarness> showOrphan(
      WidgetTester tester, {
      DropOrphanResult Function(bool confirmed, bool productionConfirmed)?
      orphanDrop,
    }) async {
      final h = JobEditorHarness(capabilities: _syncCaps);
      if (orphanDrop != null) h.sync.orphanDrop = orphanDrop;
      h.sync.preflightResult = orphanPreflight;
      await h.pumpEditor(tester, request: _prefill);
      await tester.ensureVisible(find.byKey(const Key('sync-run-preflight')));
      await tester.tap(find.byKey(const Key('sync-run-preflight')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('sync-drop-orphan-queravue_old')),
      );
      await tester.tap(find.byKey(const Key('sync-drop-orphan-queravue_old')));
      await tester.pumpAndSettle();
      return h;
    }

    Future<void> answer(WidgetTester tester, String key) async {
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    testWidgets('a confirmed drop removes the orphan from the list', (
      tester,
    ) async {
      final h = await showOrphan(tester);
      expect(find.text('Drop the orphan slot "queravue_old"?'), findsOneWidget);
      await answer(tester, 'confirm-accept');

      expect(
        h.sync.orphanDrops.map((d) => (d.confirmed, d.production)).toList(),
        [(false, false), (true, false)],
      );
      expect(h.sync.orphanDrops.first.source, 'c2');
      expect(h.sync.orphanDrops.last.revision, 'r1');
      expect(find.text('• queravue_old (2.0 KiB retained)'), findsNothing);
      expect(find.text('The orphan slot was dropped.'), findsOneWidget);
    });

    testWidgets('cancelling drops nothing', (tester) async {
      final h = await showOrphan(tester);
      await answer(tester, 'confirm-cancel');

      expect(h.sync.orphanDrops.single.confirmed, isFalse);
      expect(find.text('• queravue_old (2.0 KiB retained)'), findsOneWidget);
    });

    testWidgets('a production source asks a second time', (tester) async {
      final h = await showOrphan(
        tester,
        orphanDrop: (confirmed, productionConfirmed) =>
            switch ((confirmed, productionConfirmed)) {
              (true, true) => const DropOrphanResult(
                dropped: true,
                production: true,
                sourceRevision: 'r1',
              ),
              (true, false) => const DropOrphanResult(
                production: true,
                sourceRevision: 'r1',
                failure: CompareFailure(
                  CompareErrorKind.confirmationRequired,
                  'the source connection is flagged production',
                ),
              ),
              _ => const DropOrphanResult(
                production: true,
                sourceRevision: 'r1',
                failure: CompareFailure(
                  CompareErrorKind.confirmationRequired,
                  'dropping an orphan slot requires confirmation',
                  hint: 'No job here owns this slot.',
                ),
              ),
            },
      );
      await answer(tester, 'confirm-accept');

      expect(find.text('Drop "queravue_old" in production?'), findsOneWidget);
      await answer(tester, 'confirm-accept');

      expect(
        h.sync.orphanDrops.map((d) => (d.confirmed, d.production)).toList(),
        [(false, false), (true, false), (true, true)],
      );
      expect(h.sync.orphanDrops.map((d) => d.revision), ['', 'r1', 'r1']);
      expect(find.text('• queravue_old (2.0 KiB retained)'), findsNothing);
    });

    testWidgets('a slot in use stays listed with the reason', (tester) async {
      await showOrphan(
        tester,
        orphanDrop: (confirmed, _) => confirmed
            ? const DropOrphanResult(
                failure: CompareFailure(
                  CompareErrorKind.conflict,
                  'the slot is in use by another connection',
                  hint: 'Stop whatever reads it, then try again.',
                ),
              )
            : const DropOrphanResult(
                failure: CompareFailure(
                  CompareErrorKind.confirmationRequired,
                  'dropping an orphan slot requires confirmation',
                  hint: 'No job here owns this slot.',
                ),
              ),
      );
      await answer(tester, 'confirm-accept');

      expect(
        find.text(
          'the slot is in use by another connection '
          'Stop whatever reads it, then try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('• queravue_old (2.0 KiB retained)'), findsOneWidget);
    });

    Future<JobEditorHarness> launchWithOrphan(WidgetTester tester) async {
      final h = JobEditorHarness(capabilities: _syncCaps);
      h.sync.preflightResult = orphanPreflight;
      await h.pumpLauncher(tester, _prefill);
      await tester.ensureVisible(find.byKey(const Key('sync-run-preflight')));
      await tester.tap(find.byKey(const Key('sync-run-preflight')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('sync-drop-orphan-queravue_old')),
      );
      return h;
    }

    Future<void> closeEditor(WidgetTester tester) async {
      await tester.tap(find.byKey(const Key('job-editor-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sync-preflight')), findsNothing);
    }

    testWidgets(
      'a name the source no longer holds is forgotten only on request',
      (tester) async {
        final h = await showOrphan(
          tester,
          orphanDrop: (_, _) =>
              const DropOrphanResult(missing: true, sourceRevision: 'r2'),
        );
        h.sync.orphanDrop = (_, _) => h.sync.orphanDrops.last.forget
            ? const DropOrphanResult(forgotten: true, sourceRevision: 'r2')
            : const DropOrphanResult(missing: true, sourceRevision: 'r2');
        expect(find.text('Forget "queravue_old"?'), findsOneWidget);
        expect(find.text('• queravue_old (2.0 KiB retained)'), findsOneWidget);
        await answer(tester, 'confirm-accept');

        expect(
          h.sync.orphanDrops.map((d) => (d.forget, d.revision, d.confirmed)),
          [(false, '', false), (true, 'r2', false)],
        );
        expect(find.text('• queravue_old (2.0 KiB retained)'), findsNothing);
        expect(find.text('The record was forgotten.'), findsOneWidget);
      },
    );

    testWidgets('a second click waits for the first; closing cancels it', (
      tester,
    ) async {
      final h = await launchWithOrphan(tester);
      final gate = h.sync.orphanGate = Completer<void>();
      final drop = find.byKey(const Key('sync-drop-orphan-queravue_old'));
      await tester.tap(drop);
      await tester.pump();
      expect(tester.widget<TextButton>(drop).onPressed, isNull);
      await tester.tap(drop, warnIfMissed: false);
      await tester.pump();
      expect(h.sync.orphanDrops, hasLength(1));

      await closeEditor(tester);
      expect(h.sync.orphanCancels, 1);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sync-slot-dialog')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'a confirmed drop that ends after the editor closed is ignored',
      (tester) async {
        final h = await launchWithOrphan(tester);
        final gate = h.sync.orphanGate = Completer<void>();
        h.sync.gateConfirmedOnly = true;
        await tester.tap(
          find.byKey(const Key('sync-drop-orphan-queravue_old')),
        );
        await tester.pumpAndSettle();
        await answer(tester, 'confirm-accept');
        expect(h.sync.orphanDrops.last.confirmed, isTrue);

        await closeEditor(tester);
        gate.complete();
        await tester.pumpAndSettle();
        expect(h.sync.orphanCancels, 1);
        expect(tester.takeException(), isNull);
      },
    );
  });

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

  group('lag limit', () {
    Finder lagField() => find.descendant(
      of: find.byKey(const Key('sync-lag-limit')),
      matching: find.byType(TextField),
    );
    String lagText(WidgetTester tester) =>
        tester.widget<TextField>(lagField()).controller!.text;
    FilledButton save(WidgetTester tester) =>
        tester.widget<FilledButton>(find.byKey(const Key('job-editor-save')));
    String problem(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const Key('job-editor-problem'))).data!;

    Future<void> type(WidgetTester tester, String text) async {
      await tester.ensureVisible(lagField());
      await tester.enterText(lagField(), text);
      await tester.pumpAndSettle();
    }

    Future<void> preflightAndSave(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(const Key('sync-run-preflight')));
      await tester.tap(find.byKey(const Key('sync-run-preflight')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('job-editor-save')));
      await tester.pumpAndSettle();
    }

    testWidgets('a value past 24 hours is shown as an error, not capped', (
      tester,
    ) async {
      final h = JobEditorHarness(capabilities: _syncCaps);
      h.sync.preflightResult = const PreflightModel();
      await h.pumpEditor(tester, request: _prefill);

      await type(tester, '1440');
      expect(find.text(lagLimitProblem), findsNothing);
      await type(tester, '14400');
      expect(lagText(tester), '14400');
      expect(find.text(lagLimitProblem), findsNWidgets(2));
      expect(problem(tester), lagLimitProblem);
      expect(save(tester).onPressed, isNull);

      await type(tester, '90');
      expect(find.text(lagLimitProblem), findsNothing);
      await preflightAndSave(tester);
      expect(h.editor.saves.single.draft.sync.lagLimitSeconds, 90 * 60);
    });

    testWidgets('malformed or zero input blocks saving; blank is the default', (
      tester,
    ) async {
      final h = JobEditorHarness(capabilities: _syncCaps);
      h.sync.preflightResult = const PreflightModel();
      await h.pumpEditor(tester, request: _prefill);
      await tester.ensureVisible(find.byKey(const Key('sync-run-preflight')));
      await tester.tap(find.byKey(const Key('sync-run-preflight')));
      await tester.pumpAndSettle();
      expect(save(tester).onPressed, isNotNull);

      for (final bad in ['1.5', '90s', '0', '1:60', '-5']) {
        await type(tester, bad);
        expect(lagText(tester), bad);
        expect(problem(tester), lagLimitProblem, reason: bad);
        expect(save(tester).onPressed, isNull, reason: bad);
      }

      await type(tester, '');
      expect(find.text(lagLimitProblem), findsNothing);
      await preflightAndSave(tester);
      expect(h.editor.saves.single.draft.sync.lagLimitSeconds, 0);
    });

    testWidgets('a 119-second job opens as 1:59 and keeps its seconds', (
      tester,
    ) async {
      final h = JobEditorHarness(capabilities: _syncCaps);
      h.sync.preflightResult = const PreflightModel();
      final job = _prefill.prefill!;
      h.editor.stored = job.copyWith(
        id: 'j9',
        version: 3,
        sync: job.sync.copyWith(lagLimitSeconds: 119),
      );
      await h.pumpEditor(tester, request: const JobEditorRequest(jobId: 'j9'));
      expect(lagText(tester), '1:59');

      await preflightAndSave(tester);
      expect(h.editor.saves.single.draft.sync.lagLimitSeconds, 119);
    });

    testWidgets('editing a 119-second job saves the exact new duration', (
      tester,
    ) async {
      final h = JobEditorHarness(capabilities: _syncCaps);
      h.sync.preflightResult = const PreflightModel();
      final job = _prefill.prefill!;
      h.editor.stored = job.copyWith(
        id: 'j9',
        version: 3,
        sync: job.sync.copyWith(lagLimitSeconds: 119),
      );
      await h.pumpEditor(tester, request: const JobEditorRequest(jobId: 'j9'));
      expect(lagText(tester), '1:59');
      await type(tester, '2:05');
      expect(find.text(lagLimitProblem), findsNothing);
      await preflightAndSave(tester);
      expect(h.editor.saves.single.draft.sync.lagLimitSeconds, 125);
    });
  });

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

  testWidgets(
    'an existing sync job opens as sync and saves without a connection id',
    (tester) async {
      final h = JobEditorHarness(capabilities: _syncCaps);
      h.editor.stored = const JobDraft(
        id: 'j1',
        name: 'Orders sync',
        kind: JobKind.sync,
        sync: SyncDraft(
          sourceConnectionId: 'c2',
          targetConnectionId: 'c1',
          tables: [_pair],
          sourceHandle: 'queravue_j1',
        ),
      );
      await h.pumpEditor(tester, request: const JobEditorRequest(jobId: 'j1'));
      expect(find.byKey(const Key('sync-source')), findsOneWidget);
      expect(find.text('Choose a connection.'), findsNothing);
    },
  );

  testWidgets('a duplicated sync job drops the handle owned by core', (
    tester,
  ) async {
    final h = JobEditorHarness(capabilities: _syncCaps);
    h.editor.stored = const JobDraft(
      id: 'j1',
      name: 'Orders sync',
      kind: JobKind.sync,
      sync: SyncDraft(
        sourceConnectionId: 'c2',
        targetConnectionId: 'c1',
        tables: [_pair],
        sourceHandle: 'queravue_j1',
      ),
    );
    await h.pumpEditor(
      tester,
      request: const JobEditorRequest(jobId: 'j1', duplicate: true),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byKey(const Key('job-editor'))),
    );
    final draft = container
        .read(
          jobEditorControllerProvider(
            const JobEditorRequest(jobId: 'j1', duplicate: true),
          ),
        )
        .draft;
    expect(draft.kind, JobKind.sync);
    expect(draft.sync.sourceHandle, isEmpty);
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

    testWidgets('a lost checkpoint shows the re-copy instruction', (
      tester,
    ) async {
      await openSyncJob(tester);
      sync
          .statusOf('abc-1')
          .add(
            const SyncStatusModel(
              phase: SyncPhaseModel.needsAttention,
              error: CompareFailure(
                CompareErrorKind.preflightFailed,
                'checkpoint unavailable or sync mapping changed; re-copy required',
              ),
            ),
          );
      await tester.pump();
      expect(find.text('Needs attention'), findsOneWidget);
      expect(find.textContaining('re-copy required'), findsOneWidget);
    });

    testWidgets(
      'a stream error after a status keeps the metrics and shows the error',
      (tester) async {
        await openSyncJob(tester);
        sync
            .statusOf('abc-1')
            .add(const SyncStatusModel(phase: SyncPhaseModel.streaming));
        await tester.pump();
        sync
            .statusOf('abc-1')
            .addError(GrpcError.unavailable('connection lost'));
        await tester.pump();
        expect(find.text('Streaming'), findsOneWidget);
        expect(find.byKey(const Key('sync-stream-error')), findsOneWidget);
        expect(find.textContaining('connection lost'), findsOneWidget);
      },
    );

    testWidgets('a DropSlot failure is reported instead of escaping', (
      tester,
    ) async {
      sync.dropError = GrpcError.failedPrecondition('could not stop the job');
      await openSyncJob(tester);
      await tester.tap(find.byKey(const Key('job-delete')));
      await tester.pumpAndSettle();
      expect(find.text('could not stop the job'), findsOneWidget);
      expect(h.tasks.deleted, isEmpty);
    });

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
