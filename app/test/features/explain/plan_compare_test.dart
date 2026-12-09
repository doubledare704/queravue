import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/explain.pb.dart';
import 'package:queravue/features/explain/application/plan_controller.dart';
import 'package:queravue/features/explain/domain/plan_compare.dart';
import 'package:queravue/features/explain/domain/plan_file.dart';

PlanNode _node(
  String label, {
  String object = '',
  String index = '',
  double? cost,
  double? rows,
  double? ms,
  List<PlanNode> children = const [],
}) => PlanNode(
  label: label,
  object: object,
  index: index,
  estimatedTotalCost: cost,
  actualRows: rows,
  actualTotalMs: ms,
  children: children,
);

PlanFile _file(PlanNode root, {ExplainTarget? target, PlanRawFormat? format}) =>
    PlanFile(
      target: target ?? ExplainTarget(sql: SqlExplainTarget(text: 'SELECT 1')),
      mode: explainAnalyze,
      plan: Plan(root: root, rawFormat: format),
    );

List<String> _shape(List<ComparedNode> rows) => [
  for (final row in rows)
    '${row.change.name}:${row.depth}:${(row.before ?? row.after)!.label}',
];

void main() {
  test('a reordered join still matches its inputs', () {
    final before = _file(
      _node(
        'Hash Join',
        children: [
          _node('Seq Scan', object: 'orders', cost: 10),
          _node('Index Scan', object: 'users', index: 'users_pkey', cost: 4),
        ],
      ),
    );
    final after = _file(
      _node(
        'Hash Join',
        children: [
          _node('Index Scan', object: 'users', index: 'users_pkey', cost: 6),
          _node('Seq Scan', object: 'orders', cost: 10),
        ],
      ),
    );
    final rows = comparePlans(before, after);
    expect(_shape(rows), [
      'matched:0:Hash Join',
      'matched:1:Seq Scan',
      'matched:1:Index Scan',
    ]);
    expect(rows[1].deltas, isEmpty);
    expect(rows[2].deltas.single, (label: 'cost', before: 4.0, after: 6.0));
  });

  test('unmatched subtrees become whole added and removed blocks', () {
    final before = _file(
      _node(
        'Join',
        children: [
          _node('Sort', children: [_node('Seq Scan', object: 'a')]),
        ],
      ),
    );
    final after = _file(
      _node(
        'Join',
        children: [_node('Index Scan', object: 'b', index: 'b_idx')],
      ),
    );
    expect(_shape(comparePlans(before, after)), [
      'matched:0:Join',
      'removed:1:Sort',
      'removed:2:Seq Scan',
      'added:1:Index Scan',
    ]);
  });

  test('roots of different types become one removed and one added block', () {
    final rows = comparePlans(
      _file(_node('Seq Scan', object: 'a')),
      _file(_node('Index Scan', object: 'a')),
    );
    expect(_shape(rows), ['removed:0:Seq Scan', 'added:0:Index Scan']);
  });

  test('deltas need the figure on both sides and a difference', () {
    final rows = comparePlans(
      _file(_node('Scan', cost: 5, rows: 10, ms: 2)),
      _file(_node('Scan', cost: 5, rows: 40)),
    );
    expect(rows.single.deltas, [(label: 'rows', before: 10.0, after: 40.0)]);
  });

  test('plans of different engines are refused with the reason', () {
    final mongo = _file(
      _node('COLLSCAN'),
      target: ExplainTarget(
        mongo: MongoExplainTarget(collection: 'c', command: 'find'),
      ),
    );
    expect(
      () => comparePlans(_file(_node('Scan')), mongo),
      throwsA(
        isA<PlanCompareRefusal>().having(
          (e) => e.message,
          'message',
          'These plans come from different engines (SQL and MongoDB).',
        ),
      ),
    );
    expect(
      () => comparePlans(
        _file(_node('Scan'), format: PlanRawFormat.PLAN_RAW_FORMAT_XML),
        _file(_node('Scan')),
      ),
      throwsA(isA<PlanCompareRefusal>()),
    );
  });
}
