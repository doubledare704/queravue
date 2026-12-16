import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';
import 'package:queravue/core_client/gen/queravue/v1/compare.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/tasks.pb.dart' as tpb;
import 'package:queravue/features/compare/domain/data_compare_models.dart';
import 'package:queravue/features/tasks/application/job_editor_controller.dart';
import 'package:queravue/features/tasks/data/job_draft_mapper.dart';
import 'package:queravue/features/tasks/data/job_editor_repository.dart';
import 'package:queravue/features/tasks/data/sync_repository.dart';
import 'package:queravue/features/tasks/domain/job_draft.dart';
import 'package:queravue/features/tasks/domain/sync_models.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

import '../../support/fake_job_editor.dart';
import '../../support/fake_sync.dart';
import '../../support/fake_task_manager.dart';

const _gib = 1024 * 1024 * 1024;

const _draft = JobDraft(
  name: 'Orders sync',
  kind: JobKind.sync,
  connectionId: 'c2',
  sync: SyncDraft(
    sourceConnectionId: 'c2',
    targetConnectionId: 'c1',
    tables: [
      TablePairConfig(
        source: TableRefModel(schema: 'public', table: 'orders'),
        target: TableRefModel(schema: 'public', table: 'orders'),
      ),
    ],
  ),
);

const _prefill = JobEditorRequest(prefill: _draft);

const _unboundedWal = PreflightCheckModel(
  name: 'max_slot_wal_keep_size',
  severity: PreflightSeverityModel.warning,
  message: 'max_slot_wal_keep_size is unlimited (-1)',
  fix: "Set ALTER SYSTEM SET max_slot_wal_keep_size = '2GB';",
);

void main() {
  testWidgets('unlimited source WAL must be accepted before saving', (
    tester,
  ) async {
    final h = JobEditorHarness(capabilities: {'tasks', 'agent', 'sync_pg'});
    h.sync.preflightResult = const PreflightModel(checks: [_unboundedWal]);
    await h.pumpEditor(tester, request: _prefill);
    await tester.ensureVisible(find.byKey(const Key('sync-run-preflight')));
    await tester.tap(find.byKey(const Key('sync-run-preflight')));
    await tester.pumpAndSettle();

    FilledButton save() =>
        tester.widget<FilledButton>(find.byKey(const Key('job-editor-save')));
    expect(save().onPressed, isNull);
    expect(
      find.text('Accept unlimited WAL or limit it on the source to save.'),
      findsOneWidget,
    );

    final accept = find.byKey(const Key('sync-allow-unbounded-wal'));
    await tester.ensureVisible(accept);
    await tester.tap(accept);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sync-preflight-stale')), findsNothing);
    expect(save().onPressed, isNotNull);

    await tester.tap(find.byKey(const Key('job-editor-save')));
    await tester.pumpAndSettle();
    expect(h.editor.saves.single.draft.sync.allowUnboundedWal, isTrue);
  });

  test('accepting unlimited WAL survives the proto round trip', () {
    final draft = _draft.copyWith(
      sync: _draft.sync.copyWith(allowUnboundedWal: true),
    );
    final proto = draftToProto(draft);
    expect(proto.sync.allowUnboundedWal, isTrue);
    expect(draftFromProto(proto).sync.allowUnboundedWal, isTrue);
    expect(
      tpb.SyncSpec.fromBuffer(proto.sync.writeToBuffer()).allowUnboundedWal,
      isTrue,
    );
  });

  test('a stopped slot is read from the status response', () {
    final readAt = DateTime.utc(2026, 12, 12, 9);
    final status = syncStatusFromProto(
      pb.GetSyncStatusResponse(
        retainedBytes: Int64(3 * _gib),
        holdsSlot: true,
        retainedReadAt: Timestamp.fromDateTime(readAt),
      ),
    );
    expect(status.holdsSlot, isTrue);
    expect(status.retainedUnknown, isFalse);
    expect(status.retainedBytes, 3 * _gib);
    expect(status.retainedReadAt, readAt);

    final unknown = syncStatusFromProto(
      pb.GetSyncStatusResponse(holdsSlot: true, retainedUnknown: true),
    );
    expect(unknown.retainedUnknown, isTrue);
    expect(unknown.retainedReadAt, isNull);
  });

  group('task manager', () {
    late TaskHarness h;
    late FakeSyncRepository sync;

    setUp(() {
      h = TaskHarness();
      sync = FakeSyncRepository();
    });

    Future<void> showStoppedJob(WidgetTester tester) async {
      await h.pump(
        tester,
        capabilities: const {'tasks', 'agent', 'sync_pg'},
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
        jobs: [
          fakeJob(
            'abc-1',
            name: 'Orders sync',
            kind: JobKind.sync,
            enabled: false,
          ),
        ],
      );
      // The list's status stream is a broadcast; an event sent before the
      // badge listens is lost.
      bool listening() => sync.statusOf('abc-1').hasListener;
      for (var i = 0; i < 5 && !listening(); i++) {
        await tester.pump();
      }
      expect(listening(), isTrue);
    }

    testWidgets('a stopped job that keeps its slot is flagged in the list', (
      tester,
    ) async {
      await showStoppedJob(tester);
      expect(find.byKey(const Key('job-slot-abc-1')), findsNothing);

      sync
          .statusOf('abc-1')
          .add(
            SyncStatusModel(
              phase: SyncPhaseModel.paused,
              retainedBytes: 3 * _gib,
              holdsSlot: true,
              retainedReadAt: DateTime.utc(2026, 12, 12, 9),
            ),
          );
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const Key('job-slot-abc-1')), findsOneWidget);

      await tester.tap(find.byKey(const Key('job-abc-1')));
      await tester.pump();
      await tester.pump();
      expect(
        find.textContaining('Slot holds 3.0 GiB of WAL on the source, read '),
        findsOneWidget,
      );
      expect(find.byKey(const Key('sync-drop-slot')), findsOneWidget);
    });

    testWidgets('an unreadable slot shows unknown, not zero', (tester) async {
      await showStoppedJob(tester);
      await tester.tap(find.byKey(const Key('job-abc-1')));
      await tester.pump();
      sync
          .statusOf('abc-1')
          .add(
            const SyncStatusModel(
              phase: SyncPhaseModel.paused,
              holdsSlot: true,
              retainedUnknown: true,
            ),
          );
      await tester.pump();
      expect(find.text('Unknown'), findsOneWidget);
      expect(find.textContaining('of unknown size'), findsOneWidget);
    });

    testWidgets('a stopped job without a slot shows no badge', (tester) async {
      await showStoppedJob(tester);
      sync
          .statusOf('abc-1')
          .add(const SyncStatusModel(phase: SyncPhaseModel.paused));
      await tester.pump();
      expect(find.byKey(const Key('job-slot-abc-1')), findsNothing);
    });
  });
}
