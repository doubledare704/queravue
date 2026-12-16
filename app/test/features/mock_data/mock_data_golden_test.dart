import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import 'package:queravue/features/mock_data/domain/mock_rules.dart';
import 'package:queravue/features/mock_data/presentation/rule_editor.dart';
import 'package:queravue/features/mock_data/presentation/target_list.dart';

import '../../support/builder_golden_comparator.dart';
import 'fake_mock_data.dart';

Widget _surface(Widget child, {double height = 300, double width = 760}) =>
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo),
      home: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: RepaintBoundary(
            key: const Key('mock-golden'),
            child: SizedBox(
              width: width,
              height: height,
              child: Material(
                child: Padding(padding: const EdgeInsets.all(12), child: child),
              ),
            ),
          ),
        ),
      ),
    );

Future<void> _expectGolden(WidgetTester tester, String name) async {
  await expectLater(
    find.byKey(const Key('mock-golden')),
    matchesGoldenFile('goldens/$name.png'),
  );
}

void _size(WidgetTester tester, {double width = 800, double height = 700}) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

pb.MockColumnRule _document() => pb.MockColumnRule(
  columnOrPath: 'shipping',
  nullRatio: 0.1,
  document: pb.DocumentRule(
    fields: [
      fakerRule('city', 'city'),
      pb.MockColumnRule(
        columnOrPath: 'tags',
        array: pb.ArrayRule(
          minLength: 1,
          maxLength: 4,
          element: fakerRule('', 'word'),
        ),
      ),
    ],
  ),
);

void main() {
  testWidgets('rule editor: faker rule', (tester) async {
    useBuilderGoldenComparator();
    _size(tester);
    await tester.pumpWidget(
      _surface(
        height: 150,
        MockRuleEditor(
          rule: fakerRule('email', 'email')
            ..nullRatio = 0.25
            ..unique = true,
          fakerKinds: fakerKinds,
          onChanged: (_) {},
        ),
      ),
    );
    await _expectGolden(tester, 'rule_editor_faker');
  });

  testWidgets('rule editor: nested document with an array', (tester) async {
    useBuilderGoldenComparator();
    _size(tester, height: 900);
    await tester.pumpWidget(
      _surface(
        height: 520,
        SingleChildScrollView(
          child: MockRuleEditor(
            rule: _document(),
            fakerKinds: fakerKinds,
            onChanged: (_) {},
          ),
        ),
      ),
    );
    await _expectGolden(tester, 'rule_editor_document');
  });

  testWidgets('rule editor: foreign key and weighted values', (tester) async {
    useBuilderGoldenComparator();
    _size(tester);
    await tester.pumpWidget(
      _surface(
        height: 300,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MockRuleEditor(
              scope: 'fk',
              rule: foreignKeyRule('customer_id', 'customers'),
              fakerKinds: fakerKinds,
              parents: [tableRef('customers'), tableRef('regions')],
              onChanged: (_) {},
            ),
            const SizedBox(height: 16),
            MockRuleEditor(
              scope: 'weighted',
              rule: pb.MockColumnRule(
                columnOrPath: 'status',
                weightedValues: pb.WeightedValuesRule(
                  values: [
                    textValue('paid'),
                    textValue('pending'),
                    textValue('refunded'),
                  ],
                  weights: [8, 3, 1],
                ),
              ),
              fakerKinds: fakerKinds,
              onChanged: (_) {},
            ),
          ],
        ),
      ),
    );
    await _expectGolden(tester, 'rule_editor_foreign_key_weighted');
  });

  testWidgets('target list in foreign-key order with a cycle banner', (
    tester,
  ) async {
    useBuilderGoldenComparator();
    _size(tester, height: 800);
    final nullable = cycleEdge(
      'customers',
      'orders',
      'customers_preferred_fk',
      nullable: true,
    );
    await tester.pumpWidget(
      _surface(
        height: 520,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MockCycleBanner(
              cycles: [
                pb.MockCycle(
                  edges: [
                    cycleEdge('orders', 'customers', 'orders_customer_fk'),
                    nullable,
                  ],
                ),
              ],
              onSetNull: (_) {},
              onLeaveOut: (_) {},
            ),
            const SizedBox(height: 8),
            Expanded(
              child: MockTargetList(
                selectedKey: 't:.public.orders',
                canReorder: true,
                targets: [
                  tableTarget_('regions', [], rows: 20),
                  tableTarget_('customers', [], rows: 10000),
                  tableTarget_('orders', [], rows: 1000000),
                ],
                onSelect: (_) {},
                onRowsChanged: (_, _) {},
                onRemove: (_) {},
                onMove: (_, _) {},
              ),
            ),
          ],
        ),
      ),
    );
    await _expectGolden(tester, 'target_list_cycle');
  });
}
