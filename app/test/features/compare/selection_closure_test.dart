import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';
import 'package:queravue/features/compare/domain/selection_closure.dart';

import '../../support/fake_compare.dart';

void main() {
  final rows = {
    for (final r in [
      fakeChange('table'),
      fakeChange('col', dependsOn: ['table']),
      fakeChange('idx', dependsOn: ['col']),
      fakeChange('lone'),
      fakeChange('nope', risk: ChangeRisk.unsupported),
      fakeChange('v', breaksViews: ['v_orders']),
    ])
      r.id: r,
  };

  test('selecting pulls in dependencies transitively', () {
    final r = select(rows, {}, ['idx']);
    expect(r.selected, {'idx', 'col', 'table'});
    expect(r.pulledIn, {'col', 'table'});
  });

  test('a dependency selected explicitly is not reported as pulled in', () {
    final r = select(rows, {}, ['idx', 'col']);
    expect(r.pulledIn, {'table'});
  });

  test('unsupported changes cannot be selected', () {
    expect(select(rows, {}, ['nope']).selected, isEmpty);
  });

  test('deselecting drops everything that depends on it', () {
    final r = deselect(rows, {'table', 'col', 'idx', 'lone'}, ['table']);
    expect(r.selected, {'lone'});
    expect(r.pulledIn, {'col', 'idx'});
  });

  test('deselecting a leaf leaves its dependencies', () {
    final r = deselect(rows, {'table', 'col', 'idx'}, ['idx']);
    expect(r.selected, {'table', 'col'});
    expect(r.pulledIn, isEmpty);
  });

  test('breaks need acknowledgement', () {
    expect(unacknowledgedBreaks(rows, {'v', 'lone'}, {}), ['v']);
    expect(unacknowledgedBreaks(rows, {'v'}, {'v'}), isEmpty);
  });
}
