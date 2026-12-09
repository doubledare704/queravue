import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import 'plan_file.dart';

enum PlanChange { matched, added, removed }

typedef PlanDelta = ({String label, double before, double after});

class PlanCompareRefusal implements Exception {
  const PlanCompareRefusal(this.message);

  final String message;

  @override
  String toString() => message;
}

class ComparedNode {
  const ComparedNode({
    required this.depth,
    this.before,
    this.after,
    this.deltas = const [],
  });

  final int depth;
  final PlanNode? before;
  final PlanNode? after;
  final List<PlanDelta> deltas;

  PlanChange get change => before == null
      ? PlanChange.added
      : after == null
      ? PlanChange.removed
      : PlanChange.matched;
}

// The file records no engine id, so the family comes from the target kind and
// the raw plan format.
String planFamily(PlanFile file) => file.target.hasMongo()
    ? 'MongoDB'
    : switch (file.plan.rawFormat) {
        PlanRawFormat.PLAN_RAW_FORMAT_XML => 'SQL Server',
        PlanRawFormat.PLAN_RAW_FORMAT_TEXT => 'text-format SQL',
        _ => 'SQL',
      };

List<ComparedNode> comparePlans(PlanFile before, PlanFile after) {
  final left = planFamily(before);
  final right = planFamily(after);
  if (left != right) {
    throw PlanCompareRefusal(
      'These plans come from different engines ($left and $right).',
    );
  }
  final rows = <ComparedNode>[];
  final a = before.plan.root;
  final b = after.plan.root;
  if (_key(a) == _key(b)) {
    _align(a, b, 0, rows);
  } else {
    _whole(a, 0, rows, removed: true);
    _whole(b, 0, rows, removed: false);
  }
  return rows;
}

String _key(PlanNode node) =>
    '${node.label.isEmpty ? node.operation.name : node.label}'
    '|${node.object}|${node.index}';

void _align(PlanNode a, PlanNode b, int depth, List<ComparedNode> rows) {
  rows.add(
    ComparedNode(depth: depth, before: a, after: b, deltas: _deltas(a, b)),
  );
  final unmatched = [...b.children];
  for (final child in a.children) {
    final index = unmatched.indexWhere((c) => _key(c) == _key(child));
    if (index < 0) {
      _whole(child, depth + 1, rows, removed: true);
    } else {
      _align(child, unmatched.removeAt(index), depth + 1, rows);
    }
  }
  for (final child in unmatched) {
    _whole(child, depth + 1, rows, removed: false);
  }
}

void _whole(
  PlanNode node,
  int depth,
  List<ComparedNode> rows, {
  required bool removed,
}) {
  rows.add(
    removed
        ? ComparedNode(depth: depth, before: node)
        : ComparedNode(depth: depth, after: node),
  );
  for (final child in node.children) {
    _whole(child, depth + 1, rows, removed: removed);
  }
}

List<PlanDelta> _deltas(PlanNode a, PlanNode b) {
  final rows = a.hasActualRows() && b.hasActualRows()
      ? (a.actualRows, b.actualRows)
      : a.hasEstimatedRows() && b.hasEstimatedRows()
      ? (a.estimatedRows, b.estimatedRows)
      : null;
  return [
    if (a.hasEstimatedTotalCost() && b.hasEstimatedTotalCost())
      (
        label: 'cost',
        before: a.estimatedTotalCost,
        after: b.estimatedTotalCost,
      ),
    if (rows != null) (label: 'rows', before: rows.$1, after: rows.$2),
    if (a.hasActualTotalMs() && b.hasActualTotalMs())
      (label: 'time', before: a.actualTotalMs, after: b.actualTotalMs),
  ].where((delta) => delta.before != delta.after).toList();
}
