// Frame times while scrolling a 1,000,000-row data diff in the row view, against a fake repository (no core).
//
//   cd app && flutter drive --profile -d macos \
//     --driver=test_driver/compare_perf_driver.dart \
//     --target=integration_test/compare_rowview_perf_test.dart
// or `make test-perf-compare-rowview`. Thresholds are asserted in profile mode only.
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/features/compare/application/compare_controller.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';
import 'package:queravue/features/compare/domain/data_compare_models.dart';

import '../test/support/fake_compare.dart';

const _rows = 1000000;
const _src = CompareSideRef(connectionId: 'c2', database: 'shop');
const _dst = CompareSideRef(connectionId: 'c1', database: 'shop_staging');
const _pair = TablePairConfig(
  source: TableRefModel(table: 'orders'),
  target: TableRefModel(table: 'orders'),
  keyColumns: ['id'],
);

Future<void> _scroll(WidgetTester tester, Finder list) async {
  final gesture = await tester.startGesture(
    tester.getCenter(list),
    kind: PointerDeviceKind.touch,
  );
  for (var i = 0; i < 240; i++) {
    await gesture.moveBy(Offset(0, i < 120 ? -60 : 60));
    await tester.pump();
  }
  await gesture.up();
  await tester.pump();
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('a 1,000,000-row diff scrolls within budget', (tester) async {
    final repo = FakeCompareRepository(
      proposedPairs: [_pair],
      virtualRowCount: _rows,
    );
    final h = CompareHarness(repo: repo);
    await h.pump(tester);
    h.container.read(compareControllerProvider(compareTabId).notifier)
      ..setSource(_src)
      ..setTarget(_dst);
    await tester.pump();
    await tester.tap(find.byKey(const Key('tab-Data')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('propose-pairs')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('start-data-diff')));
    await tester.pumpAndSettle();

    final list = find.byKey(const Key('data-diff-list'));
    final pagesBefore = repo.listRowsCalls.length;
    await binding.watchPerformance(
      () => _scroll(tester, list),
      reportKey: 'row_view_scroll',
    );
    expect(
      repo.listRowsCalls.length,
      greaterThan(pagesBefore),
      reason: 'the timed scroll must load another page of rows',
    );
    binding.reportData = {
      ...?binding.reportData,
      'mode': kProfileMode ? 'profile' : 'debug',
      'rows': _rows,
    };
    debugPrint('COMPARE ROW VIEW PERF ${binding.reportData}');

    if (kProfileMode) {
      final frames =
          binding.reportData!['row_view_scroll']! as Map<String, dynamic>;
      expect(
        frames['90th_percentile_frame_build_time_millis'] as num,
        lessThan(8),
        reason: 'row view scroll p90 UI frame time',
      );
    }
  });
}
