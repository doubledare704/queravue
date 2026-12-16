import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/explain.pb.dart';
import 'package:queravue/features/diagram/presentation/diagram_canvas.dart';
import 'package:queravue/features/explain/domain/plan_scene.dart';
import 'package:queravue/features/explain/presentation/plan_tree.dart';
import 'package:queravue/features/explain/presentation/plan_view.dart';

import 'plan_fixture.dart';

const _frame = Key('plan-frame');

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1120, 760);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final plan = fixturePlan();
  plan.shards.first.root.children.add(
    PlanNode(id: 'east-child', label: 'Input'),
  );
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: RepaintBoundary(
            key: _frame,
            child: PlanView(scene: PlanScene(plan)),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('tree displays rows, warnings, findings and engine figures', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.byType(PlanTree), findsOneWidget);
    expect(find.text('72 / 21'), findsNWidgets(2));
    expect(find.text('orders · orders_status'), findsOneWidget);
    expect(find.text('Time share'), findsNWidgets(2));
    expect(
      find.text('Plan figures are per loop where indicated.'),
      findsOneWidget,
    );
    expect(
      tester
          .widgetList<Icon>(
            find.descendant(
              of: find.byType(PlanTree),
              matching: find.byIcon(Icons.warning_amber),
            ),
          )
          .single
          .semanticLabel,
      'Has finding',
    );
    await expectLater(
      find.byKey(_frame),
      matchesGoldenFile('goldens/plan_tree.png'),
    );

    await tester.tap(find.text('Most time spent fetching documents.'));
    await tester.pumpAndSettle();
    expect(find.text('status = open'), findsOneWidget);
    expect(find.text('Loops'), findsOneWidget);
    await expectLater(
      find.byType(PlanDetails),
      matchesGoldenFile('goldens/plan_details.png'),
    );
  });

  testWidgets('graph uses the diagram canvas and supports finding selection', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.text('Graph'));
    await tester.pumpAndSettle();
    final canvas = tester.state<DiagramCanvasState>(find.byType(DiagramCanvas));
    final initial = canvas.scale;
    await expectLater(
      find.byKey(_frame),
      matchesGoldenFile('goldens/plan_graph.png'),
    );
    await tester.tap(find.byTooltip('Zoom in'));
    await tester.pumpAndSettle();
    expect(canvas.scale, greaterThan(initial));

    await tester.tap(find.text('Scan on the east shard.'));
    await tester.pumpAndSettle();
    expect(find.text('East Scan'), findsOneWidget);
    final rootCenter = canvas.widget.rects['root']!.center;
    expect((canvas.viewCenter - rootCenter).distance, lessThan(0.001));
    expect(find.text('Loops'), findsOneWidget);
  });

  testWidgets('rejected, shard and raw sections show their plan data', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(find.text('Rejected 1'));
    await tester.pumpAndSettle();
    expect(find.text('Collection Scan'), findsNWidgets(2));
    expect(find.text('Cost share'), findsOneWidget);
    await tester.tap(find.text('Shard west'));
    await tester.pumpAndSettle();
    expect(find.text('West Scan'), findsNWidgets(2));
    await tester.tap(find.text('Raw'));
    await tester.pumpAndSettle();
    expect(find.text('{"stage":"SHARD_MERGE"}'), findsOneWidget);
    expect(find.text('Copy raw plan'), findsOneWidget);
  });
}
