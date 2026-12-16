import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/compare/application/compare_controller.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';

import '../../support/fake_compare.dart';

const _src = CompareSideRef(connectionId: 'c2', database: 'a');
const _dst = CompareSideRef(connectionId: 'c1', database: 'b');

final _changes = [
  fakeChange('t', summary: 'Create table items'),
  fakeChange('c', summary: 'Add column sku', dependsOn: ['t']),
  fakeChange(
    'drop-x',
    table: 'legacy',
    summary: 'Drop column old',
    risk: ChangeRisk.destructive,
    breaksViews: ['v_legacy'],
  ),
  fakeChange(
    'n',
    summary: 'Alter column qty',
    risk: ChangeRisk.lossy,
    reason: 'bigint to int',
  ),
  fakeChange('u', summary: 'Exotic', risk: ChangeRisk.unsupported),
];

List<SchemaChangeRow> _renamePair({String suffix = ''}) => [
  fakeChange(
    'drop-name$suffix',
    table: 'people',
    summary: 'Drop column name$suffix',
    risk: ChangeRisk.destructive,
    possibleRenameWith: 'add-full-name$suffix',
    column: 'name$suffix',
    dropsColumn: true,
  ),
  fakeChange(
    'add-full-name$suffix',
    table: 'people',
    summary: 'Add column full_name$suffix text',
    possibleRenameWith: 'drop-name$suffix',
    column: 'full_name$suffix',
  ),
];

CompareHarness _renameHarness(List<SchemaChangeRow> changes) =>
    CompareHarness(repo: FakeCompareRepository(runs: [changes]));

Future<void> _runDiff(WidgetTester tester, CompareHarness h) async {
  final ctl = h.container.read(compareControllerProvider(compareTabId).notifier)
    ..setSource(_src)
    ..setTarget(_dst);
  await ctl.run();
  await tester.pump();
}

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

void main() {
  group('capability gating', () {
    testWidgets('no compare capability shows the unavailable notice', (
      t,
    ) async {
      await CompareHarness().pump(t, capabilities: {'execute', 'tasks'});
      expect(find.byKey(const Key('compare-unavailable')), findsOneWidget);
      expect(find.byKey(const Key('run-compare')), findsNothing);
    });

    testWidgets('compare_schema alone shows only the Schema tab', (t) async {
      await CompareHarness().pump(t, capabilities: {'compare_schema'});
      expect(find.byKey(const Key('tab-Schema')), findsOneWidget);
      expect(find.byKey(const Key('tab-Data')), findsNothing);
    });

    testWidgets('compare_data alone shows only the Data tab', (t) async {
      await CompareHarness().pump(t, capabilities: {'compare_data'});
      expect(find.byKey(const Key('tab-Schema')), findsNothing);
      expect(find.byKey(const Key('data-diff-view')), findsOneWidget);
    });

    testWidgets('engine names never matter', (t) async {
      await CompareHarness().pump(t, capabilities: {'postgres', 'mysql'});
      expect(find.byKey(const Key('compare-unavailable')), findsOneWidget);
    });

    testWidgets('actions are disabled without the capability', (t) async {
      final h = CompareHarness();
      await h.pump(t, capabilities: {'compare_data'});
      await _chord(t, LogicalKeyboardKey.keyZ);
      expect(h.repo.startCalls, isEmpty);
    });
  });

  group('schema diff', () {
    testWidgets('lists changes grouped by table with risk badges', (t) async {
      final h = CompareHarness(repo: FakeCompareRepository(runs: [_changes]));
      await h.pump(t);
      expect(find.byKey(const Key('compare-idle')), findsOneWidget);
      await _runDiff(t, h);
      expect(find.text('legacy  ·  1'), findsOneWidget);
      expect(find.text('Destructive'), findsWidgets);
      expect(find.text('Lossy'), findsWidgets);
      expect(find.byKey(const Key('breaks-drop-x')), findsOneWidget);
    });

    testWidgets('a possible rename shows a badge on both changes', (t) async {
      final h = _renameHarness([
        ..._renamePair(),
        fakeChange('add-age', table: 'people', summary: 'Add column age'),
      ]);
      await h.pump(t);
      await _runDiff(t, h);
      expect(find.byKey(const Key('rename-hint-drop-name')), findsOneWidget);
      expect(
        find.byKey(const Key('rename-hint-add-full-name')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('rename-hint-add-age')), findsNothing);
      await t.tap(find.byKey(const Key('change-drop-name')));
      await t.pump();
      expect(
        t.widget<Text>(find.byKey(const Key('rename-hint-detail'))).data,
        'Possible rename of "name" to "full_name". '
        'These are two separate changes and nothing is renamed.',
      );
    });

    testWidgets('the rename hint follows which of the two is selected', (
      t,
    ) async {
      final h = _renameHarness(_renamePair());
      await h.pump(t);
      await _runDiff(t, h);
      await t.tap(find.byKey(const Key('change-add-full-name')));
      await t.pump();
      String selection() =>
          t.widget<Text>(find.byKey(const Key('rename-hint-selection'))).data!;
      expect(selection(), contains('discards the values in "name"'));

      await t.tap(find.byKey(const Key('select-add-full-name')));
      await t.pump();
      expect(selection(), contains('Only the add is selected'));
      expect(selection(), contains('"name" keeps its values'));

      await t.tap(find.byKey(const Key('select-drop-name')));
      await t.pump();
      expect(selection(), contains('Both are selected'));
      expect(selection(), contains('drops "name" with its values'));

      await t.tap(find.byKey(const Key('select-add-full-name')));
      await t.pump();
      expect(selection(), contains('Only the drop is selected'));
    });

    testWidgets('the hint stays when a filter hides the paired drop', (
      t,
    ) async {
      final h = _renameHarness(_renamePair());
      await h.pump(t);
      await _runDiff(t, h);
      await t.tap(find.byKey(const Key('filter-safe')));
      await t.pump();
      expect(find.byKey(const Key('change-drop-name')), findsNothing);
      expect(
        find.byKey(const Key('rename-hint-add-full-name')),
        findsOneWidget,
      );
      await t.tap(find.byKey(const Key('change-add-full-name')));
      await t.pump();
      expect(
        t.widget<Text>(find.byKey(const Key('rename-hint-detail'))).data,
        contains('"name" to "full_name"'),
      );
    });

    testWidgets('a long paired type leaves the migration panel usable', (
      t,
    ) async {
      final labels = [for (var i = 0; i < 150; i++) "'label_$i'"].join(',');
      final h = _renameHarness([
        fakeChange(
          'drop-state',
          table: 'people',
          summary: 'Drop column state',
          risk: ChangeRisk.destructive,
          possibleRenameWith: 'add-status',
          column: 'state',
          dropsColumn: true,
        ),
        fakeChange(
          'add-status',
          table: 'people',
          summary: 'Add column status enum($labels)',
          possibleRenameWith: 'drop-state',
          column: 'status',
        ),
      ]);
      await h.pump(t);
      await _runDiff(t, h);
      for (final id in ['drop-state', 'add-status']) {
        await t.tap(find.byKey(Key('change-$id')));
        await t.pump();
        expect(t.takeException(), isNull);
        expect(
          find.byKey(const Key('preview-migration')).hitTestable(),
          findsOneWidget,
        );
      }
    });

    testWidgets('many paired changes each find their partner', (t) async {
      final h = _renameHarness([
        for (var i = 0; i < 1000; i++) ..._renamePair(suffix: '$i'),
      ]);
      await h.pump(t);
      await _runDiff(t, h);
      expect(find.byKey(const Key('rename-hint-drop-name0')), findsOneWidget);
      await t.tap(find.byKey(const Key('change-drop-name0')));
      await t.pump();
      expect(
        t.widget<Text>(find.byKey(const Key('rename-hint-detail'))).data,
        contains('"name0" to "full_name0"'),
      );
    });

    testWidgets('unsupported changes cannot be ticked', (t) async {
      final h = CompareHarness(repo: FakeCompareRepository(runs: [_changes]));
      await h.pump(t);
      await _runDiff(t, h);
      expect(
        t.widget<Checkbox>(find.byKey(const Key('select-u'))).onChanged,
        isNull,
      );
    });

    testWidgets('ticking a change shows the dependency closure message', (
      t,
    ) async {
      final h = CompareHarness(repo: FakeCompareRepository(runs: [_changes]));
      await h.pump(t);
      await _runDiff(t, h);
      await t.tap(find.byKey(const Key('select-c')));
      await t.pump();
      expect(find.byKey(const Key('closure-notice')), findsOneWidget);
      expect(
        find.textContaining('Also selected 1 required change'),
        findsOneWidget,
      );
      expect(
        t.widget<Checkbox>(find.byKey(const Key('select-t'))).value,
        isTrue,
      );
      await t.tap(find.byKey(const Key('select-t')));
      await t.pump();
      expect(find.textContaining('Also deselected 1 change'), findsOneWidget);
      expect(
        t.widget<Checkbox>(find.byKey(const Key('select-c'))).value,
        isFalse,
      );
    });

    testWidgets('risk filter and search narrow the list', (t) async {
      final h = CompareHarness(repo: FakeCompareRepository(runs: [_changes]));
      await h.pump(t);
      await _runDiff(t, h);
      await t.tap(find.byKey(const Key('filter-destructive')));
      await t.pump();
      expect(find.byKey(const Key('change-drop-x')), findsOneWidget);
      expect(find.byKey(const Key('change-t')), findsNothing);
      await t.tap(find.byKey(const Key('filter-destructive')));
      await t.enterText(find.byKey(const Key('change-search')), 'sku');
      await t.pump();
      expect(find.byKey(const Key('change-c')), findsOneWidget);
      expect(find.byKey(const Key('change-t')), findsNothing);
    });

    testWidgets('a long list builds only the visible rows', (t) async {
      final many = [
        for (var i = 0; i < 5000; i++) fakeChange('x$i', table: 't${i ~/ 5}'),
      ];
      final h = CompareHarness(repo: FakeCompareRepository(runs: [many]));
      await h.pump(t);
      await _runDiff(t, h);
      expect(find.byType(Checkbox).evaluate().length, lessThan(40));
      await t.drag(
        find.byKey(const Key('change-list')),
        const Offset(0, -20000),
      );
      await t.pump();
      expect(find.byType(Checkbox).evaluate().length, lessThan(40));
    });

    testWidgets('detail pane shows reason and broken views', (t) async {
      final h = CompareHarness(repo: FakeCompareRepository(runs: [_changes]));
      await h.pump(t);
      await _runDiff(t, h);
      await t.tap(find.byKey(const Key('change-n')));
      await t.pump();
      expect(find.text('bigint to int'), findsOneWidget);
      await t.tap(find.byKey(const Key('change-drop-x')));
      await t.pump();
      expect(find.text('Breaks views: v_legacy'), findsOneWidget);
    });

    testWidgets('a failed diff shows the error', (t) async {
      final repo = FakeCompareRepository()
        ..startError = const CompareFailure(
          CompareErrorKind.unsupported,
          'Engines differ',
        );
      final h = CompareHarness(repo: repo);
      await h.pump(t);
      await _runDiff(t, h);
      expect(find.text('Engines differ'), findsOneWidget);
    });

    testWidgets('no differences is said plainly', (t) async {
      final h = CompareHarness();
      await h.pump(t);
      await _runDiff(t, h);
      expect(find.byKey(const Key('compare-no-differences')), findsOneWidget);
    });
  });

  group('migration and apply', () {
    testWidgets('preview lists statements and marks destructive ones', (
      t,
    ) async {
      final h = CompareHarness(repo: FakeCompareRepository(runs: [_changes]));
      await h.pump(t);
      await _runDiff(t, h);
      await t.tap(find.byKey(const Key('select-t')));
      await t.tap(find.byKey(const Key('select-drop-x')));
      await t.pump();
      await t.tap(find.byKey(const Key('preview-migration')));
      await t.pump();
      expect(find.byKey(const Key('statement-0')), findsOneWidget);
      expect(find.byIcon(Icons.warning_amber), findsOneWidget);
      expect(find.text('One transaction'), findsOneWidget);
    });

    testWidgets('breaking a view blocks apply until acknowledged', (t) async {
      final h = CompareHarness(repo: FakeCompareRepository(runs: [_changes]));
      await h.pump(t);
      await _runDiff(t, h);
      await t.tap(find.byKey(const Key('select-drop-x')));
      await t.pump();
      expect(find.byKey(const Key('breaks-section')), findsOneWidget);
      await t.tap(find.byKey(const Key('preview-migration')));
      await t.pump();
      FilledButton apply() =>
          t.widget<FilledButton>(find.byKey(const Key('apply-migration')));
      expect(apply().onPressed, isNull);
      await t.tap(find.byKey(const Key('ack-drop-x')));
      await t.pump();
      expect(apply().onPressed, isNotNull);
    });

    testWidgets('apply confirms, passes the acknowledgement, shows the proof', (
      t,
    ) async {
      final h = CompareHarness(
        repo: FakeCompareRepository(runs: [_changes, []]),
      );
      await h.pump(t);
      await _runDiff(t, h);
      await t.tap(find.byKey(const Key('select-drop-x')));
      await t.pump();
      await t.tap(find.byKey(const Key('ack-drop-x')));
      await t.tap(find.byKey(const Key('preview-migration')));
      await t.pump();
      await t.tap(find.byKey(const Key('apply-migration')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('apply-destructive')), findsOneWidget);
      expect(h.repo.applyCalls, isEmpty);
      await t.tap(find.byKey(const Key('apply-confirm')));
      await t.pumpAndSettle();
      expect(h.repo.applyCalls.single.confirmed, isTrue);
      expect(h.repo.applyCalls.single.acknowledged, {'drop-x'});
      expect(find.byKey(const Key('proof-banner')), findsOneWidget);
    });

    testWidgets('a production target needs its name typed', (t) async {
      final h = CompareHarness(
        repo: FakeCompareRepository(runs: [_changes, []]),
        production: true,
      );
      await h.pump(t);
      await _runDiff(t, h);
      await t.tap(find.byKey(const Key('select-t')));
      await t.pump();
      await t.tap(find.byKey(const Key('preview-migration')));
      await t.pump();
      await t.tap(find.byKey(const Key('apply-migration')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('apply-production')), findsOneWidget);
      FilledButton confirm() =>
          t.widget<FilledButton>(find.byKey(const Key('apply-confirm')));
      expect(confirm().onPressed, isNull);
      await t.enterText(find.byKey(const Key('apply-type-name')), 'Mongo');
      await t.pump();
      expect(confirm().onPressed, isNotNull);
      await t.tap(find.byKey(const Key('apply-cancel')));
      await t.pumpAndSettle();
      expect(h.repo.applyCalls, isEmpty);
    });
  });

  group('keyboard', () {
    testWidgets('chords run, select, preview and apply', (t) async {
      final h = CompareHarness(
        repo: FakeCompareRepository(runs: [_changes, []]),
      );
      await h.pump(t);
      final ctl =
          h.container.read(compareControllerProvider(compareTabId).notifier)
            ..setSource(_src)
            ..setTarget(_dst);
      await t.pump();
      await _chord(t, LogicalKeyboardKey.keyZ);
      expect(h.repo.startCalls, hasLength(1));
      ctl.selectAllVisible();
      await t.pump();
      await _chord(t, LogicalKeyboardKey.keyH);
      expect(h.repo.previewCalls, hasLength(1));
      await _chord(t, LogicalKeyboardKey.keyW);
      expect(h.repo.startCalls.last, (_dst, _src));
    });

    testWidgets('apply chord opens the confirmation', (t) async {
      final h = CompareHarness(repo: FakeCompareRepository(runs: [_changes]));
      await h.pump(t);
      await _runDiff(t, h);
      await t.tap(find.byKey(const Key('select-t')));
      await t.pump();
      await _chord(t, LogicalKeyboardKey.keyH);
      await _chord(t, LogicalKeyboardKey.keyY);
      expect(find.byKey(const Key('apply-dialog')), findsOneWidget);
    });

    testWidgets('arrows move and space ticks in the list', (t) async {
      final h = CompareHarness(repo: FakeCompareRepository(runs: [_changes]));
      await h.pump(t);
      await _runDiff(t, h);
      await t.tap(find.byKey(const Key('change-t')));
      await t.pump();
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.sendKeyEvent(LogicalKeyboardKey.space);
      await t.pump();
      expect(
        h.container.read(compareControllerProvider(compareTabId)).selected,
        {'c', 't'},
      );
    });
  });
}
