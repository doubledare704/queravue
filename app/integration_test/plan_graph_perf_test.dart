// Frame times while panning and zooming a 500-node plan graph. No core needed.
//
//   cd app && flutter drive --profile -d macos \
//     --driver=test_driver/perf_driver.dart \
//     --target=integration_test/plan_graph_perf_test.dart
// or `make test-perf-plan-graph`. Thresholds are asserted in profile mode only.
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/explain.pb.dart';
import 'package:queravue/features/diagram/presentation/diagram_canvas.dart';
import 'package:queravue/features/explain/domain/plan_scene.dart';
import 'package:queravue/features/explain/presentation/plan_view.dart';
import 'package:queravue/shared/theme.dart';

const _nodeCount = 500;
const _operations = [
  PlanOperation.PLAN_OPERATION_JOIN,
  PlanOperation.PLAN_OPERATION_SCAN,
  PlanOperation.PLAN_OPERATION_INDEX_SCAN,
  PlanOperation.PLAN_OPERATION_SORT,
  PlanOperation.PLAN_OPERATION_FILTER,
];

Plan _plan() {
  final nodes = [
    for (var i = 0; i < _nodeCount; i++)
      PlanNode(
        id: 'n$i',
        label: 'Operator $i',
        object: 'table_$i',
        operation: _operations[i % _operations.length],
        estimatedRows: 1000.0 + i,
        actualRows: 900.0 + i,
        actualLoops: 1,
        selfMs: 0.5 + i % 7,
        timeShare: 1 / _nodeCount,
      ),
  ];
  for (var i = _nodeCount - 1; i > 0; i--) {
    nodes[(i - 1) ~/ 2].children.add(nodes[i]);
  }
  return Plan(
    mode: ExplainMode.EXPLAIN_MODE_ANALYZE,
    root: nodes.first,
    findings: [
      PlanFinding(
        nodeId: 'n10',
        kind: PlanFindingKind.PLAN_FINDING_KIND_HOTTEST_NODE,
        message: 'hot',
      ),
    ],
  );
}

Future<void> _drag(WidgetTester tester, Offset from, Offset step) async {
  final gesture = await tester.startGesture(
    from,
    kind: PointerDeviceKind.mouse,
  );
  for (var i = 0; i < 120; i++) {
    await gesture.moveBy(i < 60 ? step : -step);
    await tester.pump();
  }
  await gesture.up();
  await tester.pump();
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('a 500-node plan graph pans and zooms within budget', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final scene = PlanScene(_plan());
    final opening = Stopwatch()..start();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: lightTheme,
          home: Scaffold(body: PlanView(scene: scene)),
        ),
      ),
    );
    await tester.tap(find.text('Graph'));
    await tester.pumpAndSettle();
    final graphMs = opening.elapsedMilliseconds;

    final canvas = tester.state<DiagramCanvasState>(find.byType(DiagramCanvas));
    final centre = tester.getCenter(find.byType(DiagramCanvas));
    final corner =
        tester.getTopLeft(find.byType(DiagramCanvas)) + const Offset(4, 4);
    await binding.watchPerformance(
      () => _drag(tester, corner, const Offset(6, 4)),
      reportKey: 'pan_fitted',
    );
    canvas.zoomBy(1.0 / canvas.scale, centre);
    await tester.pump();
    await binding.watchPerformance(
      () => _drag(tester, corner, const Offset(8, 5)),
      reportKey: 'pan_full_size',
    );

    binding.reportData = {
      ...?binding.reportData,
      'mode': kProfileMode ? 'profile' : 'debug',
      'nodes': _nodeCount,
      'graph_open_ms': graphMs,
    };
    debugPrint('PLAN GRAPH PERF ${binding.reportData}');

    if (kProfileMode) {
      for (final key in ['pan_fitted', 'pan_full_size']) {
        final frames = binding.reportData![key]! as Map<String, dynamic>;
        expect(
          frames['90th_percentile_frame_build_time_millis'] as num,
          lessThan(8),
          reason: '$key p90 UI frame time',
        );
      }
    }
  });
}
