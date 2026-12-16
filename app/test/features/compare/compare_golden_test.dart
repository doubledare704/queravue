import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/compare/application/compare_controller.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';

import '../../support/builder_golden_comparator.dart';
import '../../support/fake_compare.dart';

Future<void> _expectGolden(String name) => expectLater(
  find.byKey(const Key('compare-golden')),
  matchesGoldenFile('goldens/$name.png'),
);

final _changes = [
  fakeChange('t', summary: 'Create table items'),
  fakeChange('c', summary: 'Add column sku varchar(32)', dependsOn: ['t']),
  fakeChange(
    'drop-x',
    table: 'legacy',
    summary: 'Drop column old_total',
    risk: ChangeRisk.destructive,
    breaksViews: ['v_legacy'],
  ),
  fakeChange(
    'n',
    table: 'legacy',
    summary: 'Alter column qty: bigint to int',
    risk: ChangeRisk.lossy,
  ),
  fakeChange(
    'u',
    table: 'legacy',
    summary: 'Exotic index',
    risk: ChangeRisk.unsupported,
  ),
];

Future<CompareHarness> _ready(
  WidgetTester t, {
  List<List<SchemaChangeRow>>? runs,
}) async {
  final h = CompareHarness(
    repo: FakeCompareRepository(runs: runs ?? [_changes]),
  );
  await h.pump(t, size: const Size(1200, 640));
  h.container.read(compareControllerProvider(compareTabId).notifier)
    ..setSource(const CompareSideRef(connectionId: 'c2', database: 'shop'))
    ..setTarget(
      const CompareSideRef(connectionId: 'c1', database: 'shop_staging'),
    );
  await h.container
      .read(compareControllerProvider(compareTabId).notifier)
      .run();
  await t.pump();
  return h;
}

void main() {
  setUp(useBuilderGoldenComparator);

  testWidgets('change list with closure notice', (t) async {
    final h = await _ready(t);
    h.container
        .read(compareControllerProvider(compareTabId).notifier)
        .toggle('c');
    await t.tap(find.byKey(const Key('change-drop-x')));
    await t.pump();
    await _expectGolden('schema_changes');
  });

  testWidgets('migration preview with view-break acknowledgement', (t) async {
    final h = await _ready(t);
    final ctl =
        h.container.read(compareControllerProvider(compareTabId).notifier)
          ..toggle('c')
          ..toggle('drop-x');
    await ctl.buildPreview();
    await t.pump();
    await _expectGolden('migration_preview');
  });

  testWidgets('zero-difference proof after apply', (t) async {
    final h = await _ready(t, runs: [_changes, []]);
    final ctl = h.container.read(
      compareControllerProvider(compareTabId).notifier,
    )..toggle('t');
    await ctl.buildPreview();
    await ctl.apply(confirmed: true);
    await t.pump();
    await _expectGolden('zero_difference_proof');
  });
}
