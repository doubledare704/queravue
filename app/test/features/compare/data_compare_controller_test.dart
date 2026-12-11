import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/compare/application/compare_controller.dart';
import 'package:queravue/features/compare/application/data_compare_controller.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';
import 'package:queravue/features/compare/domain/data_compare_models.dart';

import '../../support/fake_compare.dart';

const _src = CompareSideRef(connectionId: 'c2', database: 'shop');
const _dst = CompareSideRef(connectionId: 'c1', database: 'shop_staging');

final _pair = const TablePairConfig(
  source: TableRefModel(table: 'orders'),
  target: TableRefModel(table: 'orders'),
  keyColumns: ['id'],
);

({ProviderContainer c, FakeCompareRepository repo}) _mount({
  FakeCompareRepository? repo,
}) {
  final r =
      repo ??
      FakeCompareRepository(
        proposedPairs: [_pair],
        dataRuns: [
          [
            const PairCountsModel(
              pair: 0,
              onlySource: 1,
              onlyTarget: 1,
              changed: 1,
              same: 97,
              columnsCompared: 3,
              columnsTotal: 3,
            ),
          ],
          [
            const PairCountsModel(
              pair: 0,
              same: 100,
              columnsCompared: 3,
              columnsTotal: 3,
            ),
          ],
        ],
        diffRowsByPair: {
          0: const [
            DiffRowRefModel(
              key: DiffRowKey(['1']),
              kind: DiffRowKind.onlySource,
            ),
            DiffRowRefModel(key: DiffRowKey(['2']), kind: DiffRowKind.changed),
            DiffRowRefModel(
              key: DiffRowKey(['3']),
              kind: DiffRowKind.onlyTarget,
            ),
          ],
        },
      );
  final h = CompareHarness(repo: r);
  final c = h.makeContainer();
  c.listen(compareControllerProvider('t'), (_, _) {});
  c.listen(dataCompareControllerProvider('t'), (_, _) {});
  c.read(compareControllerProvider('t').notifier)
    ..setSource(_src)
    ..setTarget(_dst);
  return (c: c, repo: r);
}

void main() {
  test('proposePairs populates pairs and refused errors', () async {
    final m = _mount();
    m.repo.proposedRefused = const [
      CompareFailure(
        CompareErrorKind.unmappedColumns,
        'legacy has unmapped columns',
        hint: 'Ignore or map them',
      ),
    ];
    final ctl = m.c.read(dataCompareControllerProvider('t').notifier);
    await ctl.proposePairs();
    final s = m.c.read(dataCompareControllerProvider('t'));
    expect(s.pairs, [_pair]);
    expect(s.refused, hasLength(1));
    expect(s.refused.single.kind, CompareErrorKind.unmappedColumns);
  });

  test(
    'startDataDiff streams progress, counts, and loads first page',
    () async {
      final m = _mount();
      final ctl = m.c.read(dataCompareControllerProvider('t').notifier);
      await ctl.proposePairs();
      await ctl.startDataDiff();
      final s = m.c.read(dataCompareControllerProvider('t'));
      expect(s.phase, DiffPhase.ready);
      expect(s.diffId, 'dd0');
      expect(s.pairCounts[0]?.totalDiff, 3);
      expect(s.rows, hasLength(3));
      expect(s.focusedIndex, 0);
      expect(s.focusedRowPair, isNotNull);
    },
  );

  test('cancelDataDiff stops running diff and keeps pairs', () async {
    final m = _mount();
    m.repo.holdDataDiff = Completer<void>();
    final ctl = m.c.read(dataCompareControllerProvider('t').notifier);
    await ctl.proposePairs();
    final future = ctl.startDataDiff();
    await Future<void>.delayed(Duration.zero);
    expect(
      m.c.read(dataCompareControllerProvider('t')).phase,
      DiffPhase.running,
    );
    ctl.cancelDataDiff();
    m.repo.holdDataDiff!.complete();
    await future;
    final s = m.c.read(dataCompareControllerProvider('t'));
    expect(s.phase, DiffPhase.idle);
    expect(s.pairs, [_pair]);
  });

  test('paging loads next page and filters reload from page 0', () async {
    final m = _mount(
      repo: FakeCompareRepository(proposedPairs: [_pair], virtualRowCount: 250),
    );
    final ctl = m.c.read(dataCompareControllerProvider('t').notifier);
    await ctl.proposePairs();
    await ctl.startDataDiff();
    var s = m.c.read(dataCompareControllerProvider('t'));
    expect(s.rows, hasLength(100));
    expect(s.nextPageToken, '100');

    await ctl.loadNextPage();
    s = m.c.read(dataCompareControllerProvider('t'));
    expect(s.rows, hasLength(200));

    await ctl.setKindFilter(DiffRowKind.changed);
    s = m.c.read(dataCompareControllerProvider('t'));
    expect(s.rows.every((r) => r.kind == DiffRowKind.changed), isTrue);

    await ctl.setKeyFilter('42');
    s = m.c.read(dataCompareControllerProvider('t'));
    expect(s.rows.single.key, const DiffRowKey(['42']));
  });

  test(
    'selection modes and buildSyncScript respect direction and deletes',
    () async {
      final m = _mount();
      m.repo.refuseTargetToSource = true;
      final ctl = m.c.read(dataCompareControllerProvider('t').notifier);
      await ctl.proposePairs();
      await ctl.startDataDiff();

      ctl.toggleRowSelection(const DiffRowKey(['2']));
      ctl.setIncludeDeletes(true);
      await ctl.buildSyncScript();
      var s = m.c.read(dataCompareControllerProvider('t'));
      expect(s.scriptPreview, isNotNull);
      expect(m.repo.buildSyncCalls.last.selections.single.keys, [
        const DiffRowKey(['2']),
      ]);

      ctl.setDirection(SyncDirection.targetToSource);
      await ctl.buildSyncScript();
      s = m.c.read(dataCompareControllerProvider('t'));
      expect(s.error, contains('Target to source'));
    },
  );

  test('dryRun, apply with CONFLICT keys, and re-diff proof', () async {
    final m = _mount();
    m.repo.conflictKeys = const [
      DiffRowKey(['2']),
    ];
    final ctl = m.c.read(dataCompareControllerProvider('t').notifier);
    await ctl.proposePairs();
    await ctl.startDataDiff();

    await ctl.applySync(dryRun: true, confirmed: false);
    var s = m.c.read(dataCompareControllerProvider('t'));
    expect(s.dryRunOutcome?.inserted, 1);
    expect(s.applyOutcome, isNull);
    expect(s.rowsStale, isFalse);

    await ctl.applySync(dryRun: false, confirmed: true);
    s = m.c.read(dataCompareControllerProvider('t'));
    expect(s.applyOutcome?.conflicts, 1);
    expect(s.applyOutcome?.conflictKeys, const [
      DiffRowKey(['2']),
    ]);
    expect(s.rowsStale, isTrue);

    await ctl.reDiffAfterApply();
    s = m.c.read(dataCompareControllerProvider('t'));
    expect(s.zeroDifferenceProof, isTrue);
    expect(s.rowsStale, isFalse);
  });

  test(
    'typed core errors surface on startDataDiff and disposal closes diff',
    () async {
      final m = _mount();
      m.repo.dataDiffError = const CompareFailure(
        CompareErrorKind.tooLarge,
        'Diff exceeded 2 GiB disk cap',
      );
      final ctl = m.c.read(dataCompareControllerProvider('t').notifier);
      await ctl.proposePairs();
      await ctl.startDataDiff();
      expect(
        m.c.read(dataCompareControllerProvider('t')).phase,
        DiffPhase.failed,
      );
      expect(
        m.c.read(dataCompareControllerProvider('t')).error,
        contains('2 GiB'),
      );

      m.repo.dataDiffError = null;
      await ctl.startDataDiff();
      m.c.invalidate(dataCompareControllerProvider('t'));
      expect(m.repo.closed, contains('dd1'));
    },
  );

  test(
    'editing or removing a pair after a ready diff invalidates canApply',
    () async {
      const pair2 = TablePairConfig(
        source: TableRefModel(table: 'items'),
        target: TableRefModel(table: 'items'),
        keyColumns: ['id'],
      );
      final m = _mount(
        repo: FakeCompareRepository(
          proposedPairs: [_pair, pair2],
          dataRuns: [
            [
              const PairCountsModel(pair: 0, changed: 1),
              const PairCountsModel(pair: 1, changed: 1),
            ],
            [const PairCountsModel(pair: 0, changed: 1)],
          ],
        ),
      );
      final ctl = m.c.read(dataCompareControllerProvider('t').notifier);
      await ctl.proposePairs();
      await ctl.startDataDiff();
      expect(m.c.read(dataCompareControllerProvider('t')).canApply, isTrue);

      ctl.removePair(0);
      var s = m.c.read(dataCompareControllerProvider('t'));
      expect(s.phase, DiffPhase.idle);
      expect(s.canApply, isFalse);
      expect(m.repo.closed, contains('dd0'));

      await ctl.startDataDiff();
      expect(m.c.read(dataCompareControllerProvider('t')).canApply, isTrue);
      ctl.updatePair(0, pair2.copyWith(keyColumns: ['tenant_id', 'id']));
      s = m.c.read(dataCompareControllerProvider('t'));
      expect(s.phase, DiffPhase.idle);
      expect(s.canApply, isFalse);
      expect(m.repo.closed, contains('dd1'));
    },
  );

  test(
    'out-of-order listDiffRows and getRowPairs responses are dropped',
    () async {
      const pair2 = TablePairConfig(
        source: TableRefModel(table: 'items'),
        target: TableRefModel(table: 'items'),
        keyColumns: ['id'],
      );
      final m = _mount(
        repo: FakeCompareRepository(proposedPairs: [_pair, pair2]),
      );
      final ctl = m.c.read(dataCompareControllerProvider('t').notifier);
      await ctl.proposePairs();
      await ctl.startDataDiff();

      final firstCompleter = Completer<DiffRowsPage>();
      final secondCompleter = Completer<DiffRowsPage>();
      m.repo.onListDiffRows = (call) {
        if (call.kind == DiffRowKind.onlySource) return firstCompleter.future;
        return secondCompleter.future;
      };

      final f1 = ctl.setKindFilter(DiffRowKind.onlySource);
      final f2 = ctl.setKindFilter(DiffRowKind.changed);
      secondCompleter.complete(
        const DiffRowsPage(
          rows: [
            DiffRowRefModel(key: DiffRowKey(['2']), kind: DiffRowKind.changed),
          ],
        ),
      );
      await f2;
      firstCompleter.complete(
        const DiffRowsPage(
          rows: [
            DiffRowRefModel(
              key: DiffRowKey(['1']),
              kind: DiffRowKind.onlySource,
            ),
          ],
        ),
      );
      await f1;

      final s = m.c.read(dataCompareControllerProvider('t'));
      expect(s.kindFilter, DiffRowKind.changed);
      expect(s.rows.single.kind, DiffRowKind.changed);
      expect(s.rows.single.key, const DiffRowKey(['2']));

      // Out-of-order getRowPairs across pair switch is dropped.
      final pair0RowCompleter = Completer<List<RowPairData>>();
      m.repo.onListDiffRows = null;
      m.repo.onGetRowPairs = (pair, keys) {
        if (pair == 0) return pair0RowCompleter.future;
        return Future.value(const []);
      };
      final focusFuture = ctl.focusRow(0);
      await ctl.selectPair(1);
      pair0RowCompleter.complete(const [
        RowPairData(
          key: DiffRowKey(['2']),
          source: RowSideData(present: true, columns: ['id'], values: ['2']),
          target: RowSideData(present: true, columns: ['id'], values: ['2']),
        ),
      ]);
      await focusFuture;
      expect(m.c.read(dataCompareControllerProvider('t')).rowPairs, isEmpty);
    },
  );

  test('cancelling or failing mid non-dry-run apply marks run stale', () async {
    final m = _mount();
    m.repo.holdApplySync = Completer<void>();
    final ctl = m.c.read(dataCompareControllerProvider('t').notifier);
    await ctl.proposePairs();
    await ctl.startDataDiff();

    final applyFuture = ctl.applySync(dryRun: false, confirmed: true);
    await Future<void>.delayed(Duration.zero);
    expect(m.c.read(dataCompareControllerProvider('t')).applying, isTrue);

    ctl.cancelApply();
    m.repo.holdApplySync!.complete();
    m.repo.holdApplySync = null;
    await applyFuture;

    var s = m.c.read(dataCompareControllerProvider('t'));
    expect(s.phase, DiffPhase.idle);
    expect(s.canApply, isFalse);
    expect(
      s.error,
      'Apply was interrupted; re-run the comparison to see what changed',
    );

    await ctl.startDataDiff();
    m.repo.applySyncError = const CompareFailure(
      CompareErrorKind.invalid,
      'Batch failed',
    );
    await ctl.applySync(dryRun: false, confirmed: true);
    s = m.c.read(dataCompareControllerProvider('t'));
    expect(s.phase, DiffPhase.idle);
    expect(s.canApply, isFalse);
    expect(s.error, contains('Apply was interrupted'));
  });

  test('sides changed during apply re-sync when apply completes', () async {
    final m = _mount();
    m.repo.holdApplySync = Completer<void>();
    final ctl = m.c.read(dataCompareControllerProvider('t').notifier);
    await ctl.proposePairs();
    await ctl.startDataDiff();

    final applyFuture = ctl.applySync(dryRun: false, confirmed: true);
    await Future<void>.delayed(Duration.zero);
    await m.c.read(compareControllerProvider('t').notifier).swapSides();
    expect(m.c.read(dataCompareControllerProvider('t')).source, _src);

    m.repo.holdApplySync!.complete();
    await applyFuture;
    final s = m.c.read(dataCompareControllerProvider('t'));
    expect(s.source, _dst);
    expect(s.target, _src);
  });
}
