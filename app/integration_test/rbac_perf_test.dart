// Frame times while scrolling 5,000 principals and the time to the first page, against a fake repository (no core).
//
//   cd app && flutter drive --profile -d macos \
//     --driver=test_driver/rbac_perf_driver.dart \
//     --target=integration_test/rbac_perf_test.dart
// or `make test-perf-rbac`. Thresholds are asserted in profile mode only.
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';

import '../test/support/fake_rbac_repository.dart';
import '../test/support/rbac_harness.dart';

import 'package:queravue/features/rbac/application/rbac_providers.dart';

const _principals = 5000;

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

  testWidgets('5,000 principals: first page and scroll within budget', (
    tester,
  ) async {
    final repo = FakeRbacRepository()
      ..principals = [
        for (var i = 0; i < _principals; i++) fakePrincipal('user$i'),
      ];
    final container = makeRbacContainer(
      repo,
      extra: [rbacSessionIdProvider(rbacConnection).overrideWithValue('s1')],
    );
    final started = Stopwatch()..start();
    await tester.pumpWidget(rbacApp(container));
    while (find.byKey(const Key('rbac-row-user0')).evaluate().isEmpty) {
      await tester.pump(const Duration(milliseconds: 5));
    }
    final firstPage = started.elapsed;

    final list = find.byKey(const Key('rbac-principals'));
    final pagesBefore = repo.listCalls.length;
    await binding.watchPerformance(
      () => _scroll(tester, list),
      reportKey: 'principals_scroll',
    );
    expect(repo.listCalls.length, greaterThan(pagesBefore));
    binding.reportData = {
      ...?binding.reportData,
      'mode': kProfileMode ? 'profile' : 'debug',
      'principals': _principals,
      'first_page_millis': firstPage.inMilliseconds,
    };
    debugPrint('RBAC PERF ${binding.reportData}');

    if (kProfileMode) {
      expect(firstPage.inMilliseconds, lessThan(300), reason: 'first page');
      final frames =
          binding.reportData!['principals_scroll']! as Map<String, dynamic>;
      expect(
        frames['90th_percentile_frame_build_time_millis'] as num,
        lessThan(16),
        reason: 'principals scroll p90 UI frame time',
      );
    }
  });
}
