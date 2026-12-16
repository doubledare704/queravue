import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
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

Future<void> _chord(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.alt);
  await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.alt);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
  await tester.pumpAndSettle();
}

Future<CompareHarness> _openDataTab(
  WidgetTester tester, {
  FakeCompareRepository? repo,
  bool production = false,
  Set<String> capabilities = const {'compare_schema', 'compare_data'},
}) async {
  final h = CompareHarness(repo: repo, production: production);
  await h.pump(tester, capabilities: capabilities);
  h.container.read(compareControllerProvider(compareTabId).notifier)
    ..setSource(_src)
    ..setTarget(_dst);
  await tester.pump();
  if (capabilities.contains('compare_schema') &&
      capabilities.contains('compare_data')) {
    await tester.tap(find.byKey(const Key('tab-Data')));
    await tester.pumpAndSettle();
  }
  return h;
}

void main() {
  group('pair editor and refusals', () {
    testWidgets('proposes pairs, edits key and mapping, shows refusals', (
      t,
    ) async {
      final repo = FakeCompareRepository(
        proposedPairs: [_pair],
        proposedRefused: const [
          CompareFailure(
            CompareErrorKind.unmappedColumns,
            'users has unmapped column legacy_note',
            hint: 'Map or ignore it before comparing',
          ),
          CompareFailure(
            CompareErrorKind.typesNotComparable,
            'Cross-engine text key is not comparable',
          ),
        ],
      );
      final h = await _openDataTab(t, repo: repo);
      await t.tap(find.byKey(const Key('propose-pairs')));
      await t.pump();

      expect(find.byKey(const Key('refused-pair-0')), findsOneWidget);
      expect(find.textContaining('legacy_note'), findsOneWidget);
      expect(find.byKey(const Key('refused-pair-1')), findsOneWidget);
      expect(find.textContaining('text key'), findsOneWidget);

      await t.tap(find.byKey(const Key('edit-pair-0')));
      await t.pump();
      await t.enterText(find.byKey(const Key('pair-keys-0')), 'tenant_id, id');
      await t.enterText(
        find.byKey(const Key('pair-map-0')),
        'total_cents=amount_cents',
      );
      await t.enterText(
        find.byKey(const Key('pair-ignore-src-0')),
        'debug_flag',
      );
      await t.tap(find.byKey(const Key('pair-save-0')));
      await t.pump();

      final saved = h.container
          .read(dataCompareControllerProvider(compareTabId))
          .pairs
          .single;
      expect(saved.keyColumns, ['tenant_id', 'id']);
      expect(saved.columnMap, {'total_cents': 'amount_cents'});
      expect(saved.ignoredColumns, ['debug_flag']);
    });
  });

  group('row view, script preview, and apply confirmations', () {
    testWidgets(
      'aligned row view highlights changed cells and previews script',
      (t) async {
        final repo = FakeCompareRepository(
          proposedPairs: [_pair],
          dataRuns: [
            [
              const PairCountsModel(
                pair: 0,
                onlySource: 1,
                changed: 1,
                same: 10,
                columnsCompared: 3,
                columnsTotal: 3,
              ),
            ],
          ],
          diffRowsByPair: {
            0: const [
              DiffRowRefModel(
                key: DiffRowKey(['101']),
                kind: DiffRowKind.changed,
              ),
            ],
          },
        );
        await _openDataTab(t, repo: repo);
        await t.tap(find.byKey(const Key('propose-pairs')));
        await t.pump();
        await t.tap(find.byKey(const Key('start-data-diff')));
        await t.pumpAndSettle();

        expect(find.byKey(const Key('source-row-pane')), findsOneWidget);
        expect(find.byKey(const Key('target-row-pane')), findsOneWidget);
        expect(find.byKey(const Key('cell-name-diff')), findsNWidgets(2));
        expect(find.byKey(const Key('cell-status-same')), findsNWidgets(2));

        await t.tap(find.byKey(const Key('preview-sync-script')));
        await t.pump();
        expect(find.text('Values as read at 14:35'), findsOneWidget);
        expect(find.byKey(const Key('sync-script-text')), findsOneWidget);
      },
    );

    testWidgets('refusals read as information, not as errors', (t) async {
      final repo = FakeCompareRepository(
        proposedPairs: [_pair],
        proposedRefused: const [
          CompareFailure(
            CompareErrorKind.typesNotComparable,
            'codes: cross-engine key column "code"',
          ),
        ],
      );
      await _openDataTab(t, repo: repo);
      await t.tap(find.byKey(const Key('propose-pairs')));
      await t.pump();

      expect(
        find.text('Not compared: codes: cross-engine key column "code"'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.block), findsNothing);
    });

    testWidgets('after an apply the rows are marked stale until one Re-diff', (
      t,
    ) async {
      final repo = FakeCompareRepository(
        proposedPairs: [_pair],
        dataRuns: [
          [
            const PairCountsModel(
              pair: 0,
              onlySource: 1,
              columnsCompared: 3,
              columnsTotal: 3,
            ),
          ],
        ],
        diffRowsByPair: {
          0: const [
            DiffRowRefModel(
              key: DiffRowKey(['7']),
              kind: DiffRowKind.onlySource,
            ),
          ],
        },
      );
      final h = await _openDataTab(t, repo: repo);
      await t.tap(find.byKey(const Key('propose-pairs')));
      await t.pump();
      await t.tap(find.byKey(const Key('start-data-diff')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('data-stale-banner')), findsNothing);

      await h.container
          .read(dataCompareControllerProvider(compareTabId).notifier)
          .applySync(dryRun: false, confirmed: true);
      await t.pumpAndSettle();

      expect(find.byKey(const Key('data-stale-banner')), findsOneWidget);
      expect(find.byKey(const Key('re-diff-data')), findsOneWidget);
      expect(find.byKey(const Key('re-diff-footer')), findsNothing);

      await t.tap(find.byKey(const Key('re-diff-data')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('data-stale-banner')), findsNothing);
    });

    testWidgets('production and delete confirmations gate apply', (t) async {
      final repo = FakeCompareRepository(
        proposedPairs: [_pair],
        dataRuns: [
          [
            const PairCountsModel(
              pair: 0,
              onlyTarget: 1,
              columnsCompared: 3,
              columnsTotal: 3,
            ),
          ],
        ],
        diffRowsByPair: {
          0: const [
            DiffRowRefModel(
              key: DiffRowKey(['5']),
              kind: DiffRowKind.onlyTarget,
            ),
          ],
        },
      );
      await _openDataTab(t, repo: repo, production: true);
      await t.tap(find.byKey(const Key('propose-pairs')));
      await t.pump();
      await t.tap(find.byKey(const Key('start-data-diff')));
      await t.pumpAndSettle();

      await t.tap(find.byKey(const Key('include-deletes-switch')));
      await t.pump();
      await t.tap(find.byKey(const Key('apply-sync')));
      await t.pumpAndSettle();

      expect(find.byKey(const Key('apply-dialog')), findsOneWidget);
      expect(find.byKey(const Key('apply-destructive')), findsOneWidget);
      expect(find.byKey(const Key('apply-production')), findsOneWidget);
      expect(repo.applySyncCalls, isEmpty);

      await t.enterText(find.byKey(const Key('apply-type-name')), 'Mongo');
      await t.pump();
      await t.tap(find.byKey(const Key('apply-confirm')));
      await t.pumpAndSettle();

      expect(repo.applySyncCalls, hasLength(1));
      expect(repo.applySyncCalls.single.confirmed, isTrue);
      expect(repo.applySyncCalls.single.includeDeletes, isTrue);
    });
  });

  group('capability gating and keyboard', () {
    testWidgets('data actions are disabled without compare_data', (t) async {
      final repo = FakeCompareRepository(proposedPairs: [_pair]);
      final h = await _openDataTab(
        t,
        repo: repo,
        capabilities: {'compare_schema'},
      );
      h.container
          .read(dataCompareControllerProvider(compareTabId).notifier)
          .addPair(_pair);
      await _chord(t, LogicalKeyboardKey.keyG);
      expect(repo.startDataCalls, isEmpty);
    });

    testWidgets(
      'keyboard chords start, cancel, navigate, toggle, preview, apply',
      (t) async {
        final repo = FakeCompareRepository(
          proposedPairs: [_pair],
          dataRuns: [
            [
              const PairCountsModel(
                pair: 0,
                changed: 2,
                columnsCompared: 3,
                columnsTotal: 3,
              ),
            ],
          ],
          diffRowsByPair: {
            0: const [
              DiffRowRefModel(
                key: DiffRowKey(['1']),
                kind: DiffRowKind.changed,
              ),
              DiffRowRefModel(
                key: DiffRowKey(['2']),
                kind: DiffRowKind.changed,
              ),
            ],
          },
        );
        final h = await _openDataTab(t, repo: repo);
        await t.tap(find.byKey(const Key('propose-pairs')));
        await t.pump();

        repo.holdDataDiff = Completer<void>();
        await _chord(t, LogicalKeyboardKey.keyG);
        expect(
          h.container.read(dataCompareControllerProvider(compareTabId)).phase,
          DiffPhase.running,
        );
        await _chord(t, LogicalKeyboardKey.keyX);
        repo.holdDataDiff!.complete();
        repo.holdDataDiff = null;
        await t.pumpAndSettle();
        expect(
          h.container.read(dataCompareControllerProvider(compareTabId)).phase,
          DiffPhase.idle,
        );

        await _chord(t, LogicalKeyboardKey.keyG);
        expect(
          h.container.read(dataCompareControllerProvider(compareTabId)).phase,
          DiffPhase.ready,
        );

        await _chord(t, LogicalKeyboardKey.bracketRight);
        expect(
          h.container
              .read(dataCompareControllerProvider(compareTabId))
              .focusedIndex,
          1,
        );

        await _chord(t, LogicalKeyboardKey.keyT);
        expect(
          h.container
              .read(dataCompareControllerProvider(compareTabId))
              .checkedKeys,
          {
            const DiffRowKey(['2']),
          },
        );

        await _chord(t, LogicalKeyboardKey.keyV);
        expect(repo.buildSyncCalls, hasLength(1));

        await _chord(t, LogicalKeyboardKey.keyB);
        expect(repo.applySyncCalls, hasLength(1));
      },
    );

    testWidgets('swap chord is disabled while data diff or apply is running', (
      t,
    ) async {
      final repo = FakeCompareRepository(proposedPairs: [_pair]);
      final h = await _openDataTab(t, repo: repo);
      await t.tap(find.byKey(const Key('propose-pairs')));
      await t.pump();

      repo.holdDataDiff = Completer<void>();
      await _chord(t, LogicalKeyboardKey.keyG);
      await _chord(t, LogicalKeyboardKey.keyW);
      expect(
        h.container.read(compareControllerProvider(compareTabId)).source,
        _src,
      );
      repo.holdDataDiff!.complete();
      repo.holdDataDiff = null;
      await t.pumpAndSettle();

      repo.holdApplySync = Completer<void>();
      final applyFuture = h.container
          .read(dataCompareControllerProvider(compareTabId).notifier)
          .applySync(dryRun: false, confirmed: true);
      await t.pump();
      await _chord(t, LogicalKeyboardKey.keyW);
      expect(
        h.container.read(compareControllerProvider(compareTabId)).source,
        _src,
      );
      repo.holdApplySync!.complete();
      await applyFuture;
    });
  });

  group('1,000,000-row virtualized scroll', () {
    testWidgets('builds only visible rows and scrolls smoothly', (t) async {
      final repo = FakeCompareRepository(
        proposedPairs: [_pair],
        virtualRowCount: 1000000,
      );
      await _openDataTab(t, repo: repo);
      await t.tap(find.byKey(const Key('propose-pairs')));
      await t.pump();
      await t.tap(find.byKey(const Key('start-data-diff')));
      await t.pumpAndSettle();

      final listFinder = find.byKey(const Key('data-diff-list'));
      expect(listFinder, findsOneWidget);
      expect(find.byType(Checkbox).evaluate().length, lessThan(40));

      for (var i = 0; i < 10; i++) {
        await t.drag(listFinder, const Offset(0, -1200));
        await t.pump(const Duration(milliseconds: 16));
      }
      await t.pumpAndSettle();
      expect(find.byType(Checkbox).evaluate().length, lessThan(40));
    });
  });
}
