import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/explain.pb.dart';
import 'package:queravue/features/explain/domain/plan_compare.dart';
import 'package:queravue/features/explain/presentation/plan_compare_view.dart';

import 'plan_golden.dart';

PlanNode _scan(
  String label, {
  double? cost,
  List<PlanNode> children = const [],
}) => PlanNode(
  label: label,
  object: 'orders',
  estimatedTotalCost: cost,
  children: children,
);

List<ComparedNode> _rows() => [
  ComparedNode(
    depth: 0,
    before: _scan('Hash Join', cost: 10),
    after: _scan('Hash Join', cost: 15),
    deltas: const [(label: 'cost', before: 10, after: 15)],
  ),
  ComparedNode(depth: 1, before: _scan('Sort')),
  ComparedNode(depth: 1, after: _scan('Index Scan')),
];

Widget _app(List<ComparedNode> rows) => MaterialApp(
  home: Scaffold(
    body: RepaintBoundary(
      key: const Key('frame'),
      child: PlanCompareView(
        beforeName: 'plans/before.plan.json',
        afterName: 'plans/after.plan.json',
        rows: rows,
      ),
    ),
  ),
);

void main() {
  testWidgets('shows matched, removed and added rows with delta badges', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(_rows()));
    expect(find.byKey(const Key('plan-compare-matched')), findsOneWidget);
    expect(find.byKey(const Key('plan-compare-removed')), findsOneWidget);
    expect(find.byKey(const Key('plan-compare-added')), findsOneWidget);
    expect(find.text('cost 10 → 15 (+50%)'), findsOneWidget);
    await expectPlanGolden(
      find.byKey(const Key('frame')),
      'goldens/plan_compare.png',
    );
  });

  testWidgets('builds only the visible rows and scrolls with the keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final many = [
      for (var i = 0; i < 1000; i++)
        ComparedNode(
          depth: 0,
          before: _scan('Node $i'),
          after: _scan('Node $i'),
        ),
    ];
    await tester.pumpWidget(_app(many));
    expect(
      find.byKey(const Key('plan-compare-matched')).evaluate().length,
      lessThan(20),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pump();
    expect(find.text('Node 999'), findsWidgets);
  });

  testWidgets('wrapped delta badges fit at a narrow width', (tester) async {
    tester.view.physicalSize = const Size(640, 400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _app([
        ComparedNode(
          depth: 3,
          before: _scan('Index Scan', cost: 1),
          after: _scan('Index Scan', cost: 2),
          deltas: const [
            (label: 'cost', before: 1, after: 2),
            (label: 'rows', before: 10, after: 2000),
            (label: 'time', before: 1.5, after: 1500),
            (label: 'loops', before: 1, after: 1000),
          ],
        ),
      ]),
    );
    expect(tester.takeException(), isNull);
  });
}
