import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/compare/application/compare_controller.dart';
import 'package:queravue/features/compare/data/compare_repository.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';

import '../../support/fake_compare.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

const _src = CompareSideRef(connectionId: 'c2', database: 'a');
const _dst = CompareSideRef(connectionId: 'c1', database: 'b');

({ProviderContainer c, CompareController ctl, FakeCompareRepository repo})
_make(FakeCompareRepository repo) {
  final c = ProviderContainer(
    overrides: [compareRepositoryProvider.overrideWithValue(repo)],
  );
  addTearDown(c.dispose);
  c.listen(compareControllerProvider('t'), (_, _) {});
  final ctl = c.read(compareControllerProvider('t').notifier)
    ..setSource(_src)
    ..setTarget(_dst);
  return (c: c, ctl: ctl, repo: repo);
}

void main() {
  final changes = [
    fakeChange('t'),
    fakeChange('c', dependsOn: ['t']),
    fakeChange('drop-x', risk: ChangeRisk.destructive, breaksViews: ['v1']),
  ];

  test('cannot run without both sides', () async {
    final repo = FakeCompareRepository();
    final c = ProviderContainer(
      overrides: [compareRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(c.dispose);
    c.listen(compareControllerProvider('t'), (_, _) {});
    await c.read(compareControllerProvider('t').notifier).run();
    expect(repo.startCalls, isEmpty);
  });

  test('run loads the changes', () async {
    final m = _make(FakeCompareRepository(runs: [changes]));
    await m.ctl.run();
    final s = m.c.read(compareControllerProvider('t'));
    expect(s.phase, DiffPhase.ready);
    expect(s.changes, hasLength(3));
    expect(m.repo.startCalls.single, (_src, _dst));
  });

  test('a failed run reports the core error', () async {
    final repo = FakeCompareRepository()
      ..startError = const CompareFailure(
        CompareErrorKind.unsupported,
        'Engines differ',
        hint: 'Compare data instead',
      );
    final m = _make(repo);
    await m.ctl.run();
    final s = m.c.read(compareControllerProvider('t'));
    expect(s.phase, DiffPhase.failed);
    expect(s.error, 'Engines differ. Compare data instead');
  });

  test(
    'selecting reports pulled-in dependencies and clears the preview',
    () async {
      final m = _make(FakeCompareRepository(runs: [changes]));
      await m.ctl.run();
      m.ctl.toggle('c');
      var s = m.c.read(compareControllerProvider('t'));
      expect(s.selected, {'c', 't'});
      expect(s.notice, startsWith('Also selected 1 required change: Change t'));
      await m.ctl.buildPreview();
      expect(m.c.read(compareControllerProvider('t')).preview, isNotNull);
      m.ctl.toggle('t');
      s = m.c.read(compareControllerProvider('t'));
      expect(s.selected, isEmpty);
      expect(
        s.notice,
        startsWith('Also deselected 1 change that depend on it'),
      );
      expect(s.preview, isNull);
    },
  );

  test(
    'filters narrow the list and select-all takes only the listed',
    () async {
      final m = _make(FakeCompareRepository(runs: [changes]));
      await m.ctl.run();
      m.ctl.toggleRisk(ChangeRisk.destructive);
      expect(
        m.c.read(compareControllerProvider('t')).visible.map((c) => c.id),
        ['drop-x'],
      );
      m.ctl.selectAllVisible();
      expect(m.c.read(compareControllerProvider('t')).selected, {'drop-x'});
      m.ctl.toggleRisk(ChangeRisk.destructive);
      m.ctl.setQuery('change c');
      expect(
        m.c.read(compareControllerProvider('t')).visible.map((c) => c.id),
        ['c'],
      );
    },
  );

  test('apply waits for view-break acknowledgement', () async {
    final m = _make(FakeCompareRepository(runs: [changes]));
    await m.ctl.run();
    m.ctl.toggle('drop-x');
    await m.ctl.buildPreview();
    expect(m.c.read(compareControllerProvider('t')).canApply, isFalse);
    await m.ctl.apply(confirmed: true);
    expect(m.repo.applyCalls, isEmpty);
    m.ctl.acknowledge('drop-x', value: true);
    expect(m.c.read(compareControllerProvider('t')).canApply, isTrue);
  });

  test('apply passes the confirmation and re-diffs to a zero proof', () async {
    final m = _make(FakeCompareRepository(runs: [changes, []]));
    await m.ctl.run();
    m.ctl.selectAllVisible();
    m.ctl.acknowledge('drop-x', value: true);
    await m.ctl.buildPreview();
    await m.ctl.apply(confirmed: true);
    final call = m.repo.applyCalls.single;
    expect(call.confirmed, isTrue);
    expect(call.ids, {'t', 'c', 'drop-x'});
    expect(call.acknowledged, {'drop-x'});
    final s = m.c.read(compareControllerProvider('t'));
    expect(m.repo.startCalls, hasLength(2));
    expect(s.zeroDifferenceProof, isTrue);
    expect(s.changes, isEmpty);
    expect(m.repo.closed, contains('d0'));
  });

  test(
    'a partial run is reported and the re-diff shows what is left',
    () async {
      final m = _make(
        FakeCompareRepository(
          runs: [
            changes,
            [changes[1]],
          ],
        )..applyOutcome = const MigrationOutcome(executed: 1, total: 2),
      );
      await m.ctl.run();
      m.ctl.toggle('c');
      await m.ctl.buildPreview();
      await m.ctl.apply(confirmed: true);
      final s = m.c.read(compareControllerProvider('t'));
      expect(s.outcome!.complete, isFalse);
      expect(s.zeroDifferenceProof, isFalse);
      expect(s.changes, hasLength(1));
    },
  );

  test('a refused apply keeps the diff and shows the error', () async {
    final repo = FakeCompareRepository(runs: [changes])
      ..applyError = const CompareFailure(
        CompareErrorKind.confirmationRequired,
        'Target is production',
      );
    final m = _make(repo);
    await m.ctl.run();
    m.ctl.toggle('t');
    await m.ctl.buildPreview();
    await m.ctl.apply(confirmed: false);
    final s = m.c.read(compareControllerProvider('t'));
    expect(s.error, 'Target is production');
    expect(s.phase, DiffPhase.ready);
    expect(repo.startCalls, hasLength(1));
  });

  test('swap exchanges the sides and re-runs a finished diff', () async {
    final m = _make(FakeCompareRepository(runs: [changes, []]));
    await m.ctl.run();
    await m.ctl.swapSides();
    final s = m.c.read(compareControllerProvider('t'));
    expect(s.source, _dst);
    expect(s.target, _src);
    expect(m.repo.startCalls.last, (_dst, _src));
  });

  test('cancel drops a running diff and ignores its late result', () async {
    final repo = FakeCompareRepository(runs: [changes])..hold = Completer();
    final m = _make(repo);
    final running = m.ctl.run();
    await Future<void>.delayed(Duration.zero);
    expect(m.c.read(compareControllerProvider('t')).phase, DiffPhase.running);
    m.ctl.cancelRun();
    repo.hold!.complete();
    await running;
    expect(m.c.read(compareControllerProvider('t')).phase, DiffPhase.idle);
  });

  test('a preview answered after the selection changed is discarded', () async {
    final m = _make(FakeCompareRepository(runs: [changes]));
    await m.ctl.run();
    m.ctl.toggle('t');
    m.repo.holdPreview = Completer<void>();
    final pending = m.ctl.buildPreview();
    m.ctl
      ..clearSelection()
      ..toggle('drop-x');
    m.repo.holdPreview!.complete();
    await pending;
    final s = m.c.read(compareControllerProvider('t'));
    expect(s.preview, isNull);
    expect(s.previewing, isFalse);
    expect(s.selected, {'drop-x'});
  });

  test('a second preview is refused while one is pending', () async {
    final m = _make(FakeCompareRepository(runs: [changes]));
    await m.ctl.run();
    m.ctl.toggle('t');
    m.repo.holdPreview = Completer<void>();
    final pending = m.ctl.buildPreview();
    await m.ctl.buildPreview();
    m.repo.holdPreview!.complete();
    await pending;
    expect(m.repo.previewCalls, hasLength(1));
  });

  test('sides cannot change while a migration applies', () async {
    final m = _make(FakeCompareRepository(runs: [changes, []]));
    await m.ctl.run();
    m.ctl.toggle('t');
    await m.ctl.buildPreview();
    m.repo.holdApply = Completer<void>();
    final pending = m.ctl.apply(confirmed: true);
    m.ctl.setTarget(const CompareSideRef(connectionId: 'c9'));
    m.repo.holdApply!.complete();
    await pending;
    expect(m.repo.startCalls.last, (_src, _dst));
  });

  test('a diff stream without a summary fails the run', () async {
    final m = _make(FakeCompareRepository()..omitSummary = true);
    await m.ctl.run();
    expect(m.c.read(compareControllerProvider('t')).phase, DiffPhase.failed);
  });

  test('a partial run keeps its counts and re-diffs', () async {
    final m = _make(
      FakeCompareRepository(runs: [changes, changes])
        ..applyOutcome = const MigrationOutcome(
          executed: 1,
          total: 2,
          error: 'boom',
        ),
    );
    await m.ctl.run();
    m.ctl.toggle('t');
    await m.ctl.buildPreview();
    await m.ctl.apply(confirmed: true);
    final s = m.c.read(compareControllerProvider('t'));
    expect(s.outcome!.executed, 1);
    expect(m.repo.startCalls, hasLength(2));
  });

  test('known one-sided views withhold the zero-difference proof', () async {
    final m = _make(
      FakeCompareRepository(runs: [changes, []])..notMigrated = ['public.v'],
    );
    await m.ctl.run();
    m.ctl.toggle('t');
    await m.ctl.buildPreview();
    await m.ctl.apply(confirmed: true);
    expect(m.c.read(compareControllerProvider('t')).zeroDifferenceProof, false);
  });

  test('disposing the controller closes the open diff', () async {
    final m = _make(FakeCompareRepository(runs: [changes]));
    await m.ctl.run();
    m.c.invalidate(compareControllerProvider('t'));
    await Future<void>.delayed(Duration.zero);
    expect(m.repo.closed, ['d0']);
  });
}
