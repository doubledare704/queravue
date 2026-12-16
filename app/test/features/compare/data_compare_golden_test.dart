import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/compare/application/compare_controller.dart';
import 'package:queravue/features/compare/application/data_compare_controller.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';
import 'package:queravue/features/compare/domain/data_compare_models.dart';

import '../../support/builder_golden_comparator.dart';
import '../../support/fake_compare.dart';

Future<void> _expectGolden(String name) => expectLater(
  find.byKey(const Key('compare-golden')),
  matchesGoldenFile('goldens/$name.png'),
);

final _pairs = const [
  TablePairConfig(
    source: TableRefModel(table: 'orders'),
    target: TableRefModel(table: 'orders'),
    keyColumns: ['id'],
  ),
  TablePairConfig(
    source: TableRefModel(table: 'customers'),
    target: TableRefModel(table: 'customers'),
    keyColumns: ['id'],
    ignoredColumns: ['updated_at'],
  ),
];

Future<CompareHarness> _openData(
  WidgetTester t, {
  FakeCompareRepository? repo,
}) async {
  final h = CompareHarness(
    repo:
        repo ??
        FakeCompareRepository(
          proposedPairs: _pairs,
          proposedRefused: const [
            CompareFailure(
              CompareErrorKind.unmappedColumns,
              'legacy has unmapped column old_code',
              hint: 'Map or ignore it before comparing',
            ),
          ],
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
          ],
          diffRowsByPair: {
            0: const [
              DiffRowRefModel(
                key: DiffRowKey(['101']),
                kind: DiffRowKind.changed,
              ),
              DiffRowRefModel(
                key: DiffRowKey(['102']),
                kind: DiffRowKind.onlySource,
              ),
              DiffRowRefModel(
                key: DiffRowKey(['103']),
                kind: DiffRowKind.onlyTarget,
              ),
            ],
          },
        ),
  );
  await h.pump(t, size: const Size(1280, 720));
  h.container.read(compareControllerProvider(compareTabId).notifier)
    ..setSource(const CompareSideRef(connectionId: 'c2', database: 'shop'))
    ..setTarget(
      const CompareSideRef(connectionId: 'c1', database: 'shop_staging'),
    );
  await t.pump();
  await t.tap(find.byKey(const Key('tab-Data')));
  await t.pumpAndSettle();
  return h;
}

void main() {
  setUp(useBuilderGoldenComparator);

  testWidgets('pair list with refusals', (t) async {
    await _openData(t);
    await t.tap(find.byKey(const Key('propose-pairs')));
    await t.pump();
    await _expectGolden('data_pair_list');
  });

  testWidgets('data diff progress', (t) async {
    final h = await _openData(t);
    h.repo.holdDataDiff = Completer<void>();
    await t.tap(find.byKey(const Key('propose-pairs')));
    await t.pump();
    final future = h.container
        .read(dataCompareControllerProvider(compareTabId).notifier)
        .startDataDiff();
    await t.pump();
    await _expectGolden('data_diff_progress');
    h.repo.holdDataDiff!.complete();
    await future;
  });

  testWidgets('row view with aligned panes and script preview', (t) async {
    await _openData(t);
    await t.tap(find.byKey(const Key('propose-pairs')));
    await t.pump();
    await t.tap(find.byKey(const Key('start-data-diff')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('preview-sync-script')));
    await t.pump();
    await _expectGolden('data_row_view');
  });

  testWidgets('apply result with conflicts', (t) async {
    final h = await _openData(t);
    h.repo.conflictKeys = const [
      DiffRowKey(['101']),
    ];
    await t.tap(find.byKey(const Key('propose-pairs')));
    await t.pump();
    await t.tap(find.byKey(const Key('start-data-diff')));
    await t.pumpAndSettle();
    await h.container
        .read(dataCompareControllerProvider(compareTabId).notifier)
        .applySync(dryRun: false, confirmed: true);
    await t.pump();
    await _expectGolden('data_apply_result');
  });
}
