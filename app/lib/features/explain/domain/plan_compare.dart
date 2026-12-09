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

// Files saved before the engine id was recorded fall back to a family guess
// from the target kind and the raw plan format.
String planFamily(PlanFile file) => file.target.hasMongo()
    ? 'MongoDB'
    : switch (file.plan.rawFormat) {
        PlanRawFormat.PLAN_RAW_FORMAT_XML => 'SQL Server',
        PlanRawFormat.PLAN_RAW_FORMAT_TEXT => 'text-format SQL',
        _ => 'SQL',
      };

(String, String) _identities(PlanFile before, PlanFile after) =>
    before.engine != null && after.engine != null
    ? (before.engine!, after.engine!)
    : (planFamily(before), planFamily(after));

List<ComparedNode> comparePlans(PlanFile before, PlanFile after) {
  final (left, right) = _identities(before, after);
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
    '|${node.object}|${node.index}|${_detail(node, 'alias')}';

String _detail(PlanNode node, String key) =>
    node.details.where((d) => d.key == key).firstOrNull?.value ?? '';

bool _repeated(List<PlanNode> siblings, String key) =>
    siblings.where((node) => _key(node) == key).length > 1;

void _align(
  PlanNode a,
  PlanNode b,
  int depth,
  List<ComparedNode> rows, {
  bool ambiguous = false,
}) {
  rows.add(
    ComparedNode(
      depth: depth,
      before: a,
      after: b,
      deltas: ambiguous ? const [] : _deltas(a, b),
    ),
  );
  final unmatched = [...b.children];
  for (final child in a.children) {
    final index = unmatched.indexWhere((c) => _key(c) == _key(child));
    if (index < 0) {
      _whole(child, depth + 1, rows, removed: true);
    } else {
      final key = _key(child);
      final ambiguous =
          _repeated(a.children, key) || _repeated(b.children, key);
      _align(
        child,
        unmatched.removeAt(index),
        depth + 1,
        rows,
        ambiguous: ambiguous,
      );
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

double _loops(PlanNode node) => node.hasActualLoops() ? node.actualLoops : 1;

List<PlanDelta> _deltas(PlanNode a, PlanNode b) {
  final rows = a.hasActualRows() && b.hasActualRows()
      ? (a.actualRows * _loops(a), b.actualRows * _loops(b))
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
      (
        label: 'time',
        before: a.actualTotalMs * _loops(a),
        after: b.actualTotalMs * _loops(b),
      ),
    if (a.hasActualLoops() && b.hasActualLoops())
      (label: 'loops', before: a.actualLoops, after: b.actualLoops),
  ].where((delta) => delta.before != delta.after).toList();
}
