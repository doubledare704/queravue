import 'package:fixnum/fixnum.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/mock_data/application/mock_data_controller.dart';
import 'package:queravue/features/mock_data/application/mock_data_support.dart';
import 'package:queravue/features/mock_data/data/mock_data_repository.dart';
import 'package:queravue/features/mock_data/domain/mock_models.dart';
import 'package:queravue/features/mock_data/domain/mock_rules.dart';
import 'package:queravue/features/mock_data/presentation/mock_data_tab.dart';
import 'package:queravue/features/mock_data/presentation/preview_grid.dart';
import 'package:queravue/features/mock_data/presentation/rule_editor.dart';
import 'package:queravue/features/mock_data/presentation/target_list.dart';

import 'fake_mock_data.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(find.byKey(Key(key)), text);
  await tester.pump();
}

void main() {
  group('rule editor', () {
    testWidgets('null ratio is a percentage and unique toggles', (
      tester,
    ) async {
      pb.MockColumnRule? changed;
      await tester.pumpWidget(
        _host(
          MockRuleEditor(
            rule: fakerRule('email', 'email'),
            fakerKinds: fakerKinds,
            onChanged: (rule) => changed = rule,
          ),
        ),
      );

      await _type(tester, 'rule-null-ratio', '25');
      expect(changed!.nullRatio, 0.25);

      await _type(tester, 'rule-null-ratio', '250');
      expect(changed!.nullRatio, 0.25, reason: 'out of range is ignored');

      await tester.tap(find.byKey(const Key('rule-unique')));
      expect(changed!.unique, isTrue);
    });

    testWidgets('the faker kind comes from the core list', (tester) async {
      pb.MockColumnRule? changed;
      await tester.pumpWidget(
        _host(
          MockRuleEditor(
            rule: fakerRule('email', 'email'),
            fakerKinds: fakerKinds,
            onChanged: (rule) => changed = rule,
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('rule-faker-kind')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('city').last);
      await tester.pumpAndSettle();

      expect(changed!.faker.kind, 'city');
    });

    testWidgets('changing the kind installs that rule and keeps the flags', (
      tester,
    ) async {
      pb.MockColumnRule? changed;
      await tester.pumpWidget(
        _host(
          MockRuleEditor(
            rule: fakerRule('age', 'name')
              ..nullRatio = 0.5
              ..unique = true,
            fakerKinds: fakerKinds,
            onChanged: (rule) => changed = rule,
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('rule-kind')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Integer range').last);
      await tester.pumpAndSettle();

      expect(MockRuleKind.of(changed!), MockRuleKind.intRange);
      expect(changed!.columnOrPath, 'age');
      expect(changed!.nullRatio, 0.5);
      expect(changed!.unique, isTrue);
    });

    testWidgets('range fields reject text that is not a number', (
      tester,
    ) async {
      pb.MockColumnRule? changed;
      await tester.pumpWidget(
        _host(
          MockRuleEditor(
            rule: pb.MockColumnRule(
              columnOrPath: 'age',
              intRange: pb.IntRangeRule(min: Int64(1), max: Int64(9)),
            ),
            fakerKinds: fakerKinds,
            onChanged: (rule) => changed = rule,
          ),
        ),
      );

      await _type(tester, 'rule-max', 'abc');
      expect(changed, isNull);
      await _type(tester, 'rule-max', '99');
      expect(changed!.intRange.max, Int64(99));
      expect(changed!.intRange.min, Int64(1));
    });

    testWidgets('weighted values parse to values and weights', (tester) async {
      pb.MockColumnRule? changed;
      await tester.pumpWidget(
        _host(
          MockRuleEditor(
            rule: changeRuleKind(
              pb.MockColumnRule(columnOrPath: 'status'),
              MockRuleKind.weightedValues,
              fakerKinds: fakerKinds,
              now: DateTime.utc(2026),
            ),
            fakerKinds: fakerKinds,
            onChanged: (rule) => changed = rule,
          ),
        ),
      );

      await _type(tester, 'rule-weighted', 'paid=8, pending=2, 7');

      final weighted = changed!.weightedValues;
      expect(weighted.values.map(valueText), ['paid', 'pending', '7']);
      expect(weighted.weights, [8, 2, 1]);
    });

    testWidgets('a document gains and loses nested field rules', (
      tester,
    ) async {
      var rule = pb.MockColumnRule(
        columnOrPath: 'shipping',
        document: pb.DocumentRule(fields: [fakerRule('city', 'city')]),
      );
      late StateSetter update;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return MockRuleEditor(
                rule: rule,
                fakerKinds: fakerKinds,
                onChanged: (next) => update(() => rule = next),
              );
            },
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('rule-add-field')));
      await tester.pump();
      expect(rule.document.fields.map((f) => f.columnOrPath), [
        'city',
        'field2',
      ]);

      await _type(tester, 'rule-f1-name', 'zip');
      expect(rule.document.fields[1].columnOrPath, 'zip');

      await tester.tap(find.byTooltip('Remove field').first);
      expect(rule.document.fields.map((f) => f.columnOrPath), ['zip']);
    });

    testWidgets('removing a field shows the surviving one in its place', (
      tester,
    ) async {
      var rule = pb.MockColumnRule(
        columnOrPath: 'shipping',
        document: pb.DocumentRule(
          fields: [
            fakerRule('city', 'city')..nullRatio = 0.5,
            fakerRule('zip', 'word'),
          ],
        ),
      );
      late StateSetter update;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return MockRuleEditor(
                rule: rule,
                fakerKinds: fakerKinds,
                onChanged: (next) => update(() => rule = next),
              );
            },
          ),
        ),
      );
      String shown(String key) =>
          tester.widget<TextFormField>(find.byKey(Key(key))).controller!.text;
      expect(shown('rule-f0-name'), 'city');
      expect(shown('rule-f0-null-ratio'), '50');

      await tester.tap(find.byTooltip('Remove field').first);
      await tester.pump();

      expect(shown('rule-f0-name'), 'zip');
      expect(shown('rule-f0-null-ratio'), '0');
    });

    testWidgets('a value changed elsewhere shows unless it is being typed', (
      tester,
    ) async {
      var rule = fakerRule('email', 'email');
      late StateSetter update;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return MockRuleEditor(
                rule: rule,
                fakerKinds: fakerKinds,
                onChanged: (_) {},
              );
            },
          ),
        ),
      );

      update(() => rule = rule.deepCopy()..nullRatio = 1);
      await tester.pump();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('rule-null-ratio')))
            .controller!
            .text,
        '100',
      );

      await tester.enterText(find.byKey(const Key('rule-null-ratio')), '2');
      update(() => rule = rule.deepCopy()..nullRatio = 0.5);
      await tester.pump();
      expect(
        tester
            .widget<TextFormField>(find.byKey(const Key('rule-null-ratio')))
            .controller!
            .text,
        '2',
        reason: 'the box being typed in is left alone',
      );
    });

    testWidgets('an array edits its length and its element rule', (
      tester,
    ) async {
      pb.MockColumnRule? changed;
      await tester.pumpWidget(
        _host(
          MockRuleEditor(
            rule: changeRuleKind(
              pb.MockColumnRule(columnOrPath: 'tags'),
              MockRuleKind.array,
              fakerKinds: fakerKinds,
              now: DateTime.utc(2026),
            ),
            fakerKinds: fakerKinds,
            onChanged: (rule) => changed = rule,
          ),
        ),
      );

      await _type(tester, 'rule-most-elements', '6');
      expect(changed!.array.maxLength, 6);

      await _type(tester, 'rule-element-null-ratio', '10');
      expect(changed!.array.element.nullRatio, closeTo(0.1, 1e-9));
    });

    testWidgets('a foreign key picks a parent table and existing rows', (
      tester,
    ) async {
      pb.MockColumnRule? changed;
      await tester.pumpWidget(
        _host(
          MockRuleEditor(
            rule: foreignKeyRule('customer_id', 'customers'),
            fakerKinds: fakerKinds,
            parents: [tableRef('customers'), tableRef('regions')],
            onChanged: (rule) => changed = rule,
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('rule-fk-parent')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('public.regions').last);
      await tester.pumpAndSettle();
      expect(changed!.foreignKey.parent.table, 'regions');

      await tester.tap(find.byKey(const Key('rule-fk-existing')));
      expect(changed!.foreignKey.fromExistingRows, isTrue);
    });
  });

  group('preview grid', () {
    testWidgets('says so when every column is left to the server', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MockPreviewGrid(
              preview: MockPreviewTable(
                target: pb.MockTargetRef(table: tableRef('log')),
                columns: const [],
                rows: const [],
                documents: const [],
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('mock-preview-empty')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('target list', () {
    testWidgets('edits rows, selects, reorders and removes', (tester) async {
      final calls = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              height: 300,
              child: MockTargetList(
                targets: [
                  tableTarget_('customers', [], rows: 100),
                  tableTarget_('orders', [], rows: 500),
                ],
                selectedKey: 't:.public.customers',
                canReorder: true,
                onSelect: (key) => calls.add('select $key'),
                onRowsChanged: (key, rows) => calls.add('rows $key $rows'),
                onRemove: (key) => calls.add('remove $key'),
                onMove: (key, delta) => calls.add('move $key $delta'),
              ),
            ),
          ),
        ),
      );

      await _type(tester, 'mock-rows-t:.public.orders', '2500');
      await _type(tester, 'mock-rows-t:.public.orders', '0');
      await tester.tap(find.byKey(const Key('mock-up-t:.public.orders')));
      await tester.tap(find.byKey(const Key('mock-remove-t:.public.orders')));
      await tester.tap(find.text('public.orders'));

      expect(calls, [
        'rows t:.public.orders 2500',
        'move t:.public.orders -1',
        'remove t:.public.orders',
        'select t:.public.orders',
      ]);
    });

    testWidgets('reorder arrows are absent when the graph orders targets', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MockTargetList(
              targets: [tableTarget_('customers', [])],
              selectedKey: null,
              onSelect: (_) {},
              onRowsChanged: (_, _) {},
              onRemove: (_) {},
              onMove: (_, _) {},
            ),
          ),
        ),
      );

      expect(find.byTooltip('Load earlier'), findsNothing);
    });
  });

  group('cycle banner', () {
    testWidgets('names the edges and offers both ways out', (tester) async {
      final nullable = cycleEdge(
        'customers',
        'orders',
        'customers_preferred_fk',
        nullable: true,
      );
      pb.MockCycleEdge? setNull;
      final left = <String>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: MockCycleBanner(
              cycles: [
                pb.MockCycle(
                  edges: [
                    cycleEdge('orders', 'customers', 'orders_customer_fk'),
                    nullable,
                  ],
                ),
              ],
              onSetNull: (edge) => setNull = edge,
              onLeaveOut: (table) => left.add(table.table),
            ),
          ),
        ),
      );

      expect(
        find.textContaining('public.orders → public.customers'),
        findsOneWidget,
      );
      expect(find.textContaining('(customers_preferred_fk)'), findsOneWidget);
      expect(
        find.byKey(const Key('mock-null-0-0')),
        findsNothing,
        reason: 'only nullable edges can be set to NULL',
      );

      await tester.tap(find.byKey(const Key('mock-null-0-1')));
      await tester.tap(
        find.byKey(const Key('mock-leave-out-0-t:.public.orders')),
      );

      expect(setNull!.constraintName, 'customers_preferred_fk');
      expect(left, ['orders']);
    });
  });

  group('tab', () {
    late FakeMockDataRepository repository;

    Future<ProviderContainer> pumpTab(
      WidgetTester tester, {
      bool graph = true,
    }) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      repository = FakeMockDataRepository();
      final container = ProviderContainer(
        overrides: [
          mockDataRepositoryProvider.overrideWithValue(repository),
          mockDataBindingProvider('tab').overrideWithValue((
            phase: MockPhase.loading,
            connectionId: 'conn',
            sessionId: 'session',
            collections: false,
            initialTargets: [tableOf('customers'), tableOf('orders')],
          )),
          mockDataSupportProvider('conn').overrideWithValue(
            MockDataSupport(tables: true, schemaGraph: graph),
          ),
          mockProductionProvider('conn').overrideWithValue(false),
          mockPreviewDebounceProvider.overrideWithValue(
            const Duration(milliseconds: 10),
          ),
          mockSeedSourceProvider.overrideWithValue(() => Int64(99)),
        ],
      );
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(
              body: MockDataTab(
                tab: EditorTab(
                  id: 'tab',
                  connectionId: 'conn',
                  title: 'Mock data',
                  kind: TabKind.mockData,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('lists targets, columns and a preview', (tester) async {
      await pumpTab(tester);

      expect(
        find.byKey(const Key('mock-target-t:.public.customers')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('mock-target-t:.public.orders')),
        findsOneWidget,
      );
      expect(find.text('Columns of public.customers'), findsOneWidget);
      expect(find.byKey(const Key('mock-preview-table')), findsOneWidget);
      expect(find.text('Generate 6,000 rows'), findsOneWidget);
      expect(find.byTooltip('Load earlier'), findsNothing);
    });

    testWidgets('without a schema graph the user orders the tables', (
      tester,
    ) async {
      await pumpTab(tester, graph: false);

      expect(find.byTooltip('Load earlier'), findsWidgets);
    });

    testWidgets('editing a rule refreshes the preview after a pause', (
      tester,
    ) async {
      await pumpTab(tester);
      repository.previewed.clear();

      await tester.tap(find.byKey(const Key('mock-rule-1')));
      await tester.pump();
      await _type(tester, 'rule-null-ratio', '30');
      expect(repository.previewed, isEmpty);
      await tester.pump(const Duration(milliseconds: 30));

      expect(repository.previewed, hasLength(1));
      expect(
        repository.previewed.single.targets.first.rules[1].nullRatio,
        closeTo(0.3, 1e-9),
      );
    });

    testWidgets('a failed add shows a notice and keeps the targets', (
      tester,
    ) async {
      await pumpTab(tester);
      repository.suggestFailure = const MockFailure(
        MockErrorKind.MOCK_ERROR_KIND_NETWORK,
        'connection lost',
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MockDataTab)),
      );
      await container
          .read(mockDataControllerProvider('tab').notifier)
          .addTargets([tableOf('items')]);
      await tester.pumpAndSettle();

      expect(find.text('connection lost'), findsOneWidget);
      expect(
        find.byKey(const Key('mock-target-t:.public.customers')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('mock-notice-dismiss')));
      await tester.pump();
      expect(find.byKey(const Key('mock-notice')), findsNothing);
    });

    testWidgets('a cleared seed field is not refilled by a rebuild', (
      tester,
    ) async {
      await pumpTab(tester);

      await tester.enterText(find.byKey(const Key('mock-seed')), '');
      await tester.tap(find.byKey(const Key('mock-refresh-preview')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextField>(find.byKey(const Key('mock-seed')))
            .controller!
            .text,
        '',
      );
    });

    testWidgets('new seed changes the seed field', (tester) async {
      await pumpTab(tester);

      expect(
        tester
            .widget<TextField>(find.byKey(const Key('mock-seed')))
            .controller!
            .text,
        '5',
      );
      await tester.tap(find.byKey(const Key('mock-new-seed')));
      await tester.pumpAndSettle();

      expect(
        tester
            .widget<TextField>(find.byKey(const Key('mock-seed')))
            .controller!
            .text,
        '99',
      );
    });

    testWidgets(
      'a run shows progress, offers cancel after 300 ms and a summary',
      (tester) async {
        await pumpTab(tester);
        final customers = pb.MockTargetRef(table: tableRef('customers'));
        final orders = pb.MockTargetRef(table: tableRef('orders'));

        await tester.tap(find.byKey(const Key('mock-run')));
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.byKey(const Key('mock-run-panel')), findsOneWidget);
        expect(find.byKey(const Key('mock-cancel')), findsNothing);

        repository.lastRun.add(MockProgressEvent(customers, 400, 90000));
        await tester.pump();
        expect(find.textContaining('400 / 1,000'), findsOneWidget);
        expect(find.textContaining('90,000 rows/s'), findsOneWidget);

        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byKey(const Key('mock-cancel')), findsOneWidget);

        repository.lastRun
          ..add(MockTargetDoneEvent(customers, 1000, 120))
          ..add(MockTargetDoneEvent(orders, 5000, 800))
          ..add(
            MockSummaryEvent(6000, 1000, [
              MockTargetDoneEvent(customers, 1000, 120),
              MockTargetDoneEvent(orders, 5000, 800),
            ]),
          );
        await repository.lastRun.close();
        await tester.pumpAndSettle();

        expect(
          find.text('Done: 6,000 rows committed in 1.0 s'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('mock-cancel')), findsNothing);
      },
    );

    testWidgets('cancelling reports what stayed committed', (tester) async {
      await pumpTab(tester);
      final customers = pb.MockTargetRef(table: tableRef('customers'));

      await tester.tap(find.byKey(const Key('mock-run')));
      await tester.pump(const Duration(milliseconds: 100));
      repository.lastRun.add(MockTargetDoneEvent(customers, 1000, 120));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.tap(find.byKey(const Key('mock-cancel')));
      await tester.pumpAndSettle();

      expect(
        find.text('Cancelled: at least 1,000 rows committed'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('mock-run-committed-note')), findsOneWidget);
      expect(repository.lastRun.hasListener, isFalse);
    });

    testWidgets('a failed run shows the error and the finished tables', (
      tester,
    ) async {
      await pumpTab(tester);
      final customers = pb.MockTargetRef(table: tableRef('customers'));

      await tester.tap(find.byKey(const Key('mock-run')));
      await tester.pumpAndSettle();
      repository.lastRun
        ..add(MockTargetDoneEvent(customers, 1000, 120))
        ..add(
          const MockErrorEvent(
            MockFailure(
              MockErrorKind.MOCK_ERROR_KIND_CONSTRAINT,
              'orders: violates foreign key',
            ),
          ),
        )
        ..add(
          MockSummaryEvent(1000, 130, [
            MockTargetDoneEvent(customers, 1000, 120),
          ]),
        );
      await repository.lastRun.close();
      await tester.pumpAndSettle();

      expect(
        find.text('Failed: 1,000 rows committed before the error'),
        findsOneWidget,
      );
      expect(find.text('orders: violates foreign key'), findsOneWidget);
    });

    testWidgets('a preview error is shown where the preview would be', (
      tester,
    ) async {
      await pumpTab(tester);
      repository.previewFailure = const MockFailure(
        MockErrorKind.MOCK_ERROR_KIND_PARSE,
        'min is above max',
      );
      await tester.tap(find.byKey(const Key('mock-refresh-preview')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('mock-preview-error')), findsOneWidget);
      expect(find.text('min is above max'), findsOneWidget);
    });
  });
}
