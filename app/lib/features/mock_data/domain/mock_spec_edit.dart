import 'package:fixnum/fixnum.dart';

import '../../../core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import 'mock_models.dart';

bool isLiveForeignKey(pb.MockColumnRule rule) =>
    rule.hasForeignKey() &&
    rule.nullRatio < 1 &&
    !rule.foreignKey.fromExistingRows;

int _indexOfTarget(pb.MockSpec spec, String key) =>
    spec.targets.indexWhere((t) => targetKey(t.target) == key);

pb.MockSpec _withTargets(pb.MockSpec spec, List<pb.MockTarget> targets) {
  final next = spec.deepCopy()
    ..targets.clear()
    ..targets.addAll(targets);
  return next;
}

pb.MockSpec _changeTarget(
  pb.MockSpec spec,
  String key,
  void Function(pb.MockTarget target) change,
) {
  final next = spec.deepCopy();
  final i = _indexOfTarget(next, key);
  if (i >= 0) change(next.targets[i]);
  return next;
}

pb.MockSpec setSeed(pb.MockSpec spec, Int64 seed) =>
    spec.deepCopy()..seed = seed;

pb.MockSpec setRows(pb.MockSpec spec, String key, int rows) =>
    _changeTarget(spec, key, (t) => t.rows = Int64(rows));

pb.MockSpec replaceRule(
  pb.MockSpec spec,
  String key,
  int index,
  pb.MockColumnRule rule,
) => _changeTarget(spec, key, (t) {
  if (index >= 0 && index < t.rules.length) t.rules[index] = rule;
});

pb.MockSpec removeTarget(pb.MockSpec spec, String key) => _withTargets(spec, [
  for (final t in spec.targets)
    if (targetKey(t.target) != key) t,
]);

pb.MockSpec moveTarget(pb.MockSpec spec, String key, int delta) {
  final targets = [...spec.targets];
  final from = _indexOfTarget(spec, key);
  final to = from + delta;
  if (from < 0 || to < 0 || to >= targets.length) return spec;
  targets.insert(to, targets.removeAt(from));
  return _withTargets(spec, targets);
}

/// [spec] with every parent ahead of its children, by the foreign-key rules
/// that will run. Targets keep their order otherwise; those in an unbroken
/// cycle go last.
pb.MockSpec orderByForeignKeys(pb.MockSpec spec) {
  final byKey = {for (final t in spec.targets) targetKey(t.target): t};
  final parentsOf = <String, Set<String>>{
    for (final t in spec.targets)
      if (!isCollectionTarget(t.target))
        targetKey(t.target): {
          for (final r in t.rules)
            if (isLiveForeignKey(r) &&
                byKey.containsKey(tableRefKey(r.foreignKey.parent)) &&
                tableRefKey(r.foreignKey.parent) != targetKey(t.target))
              tableRefKey(r.foreignKey.parent),
        },
  };
  final placed = <String>{};
  final ordered = <pb.MockTarget>[];
  var progress = true;
  while (progress) {
    progress = false;
    for (final t in spec.targets) {
      final key = targetKey(t.target);
      if (placed.contains(key)) continue;
      final parents = parentsOf[key] ?? const {};
      if (parents.every(placed.contains)) {
        placed.add(key);
        ordered.add(t);
        progress = true;
      }
    }
  }
  for (final t in spec.targets) {
    if (!placed.contains(targetKey(t.target))) ordered.add(t);
  }
  return _withTargets(spec, ordered);
}

bool _edgeIsLive(pb.MockSpec spec, pb.MockCycleEdge edge) {
  final childKey = tableRefKey(edge.child);
  final parentKey = tableRefKey(edge.parent);
  final child = spec.targets
      .where((t) => targetKey(t.target) == childKey)
      .firstOrNull;
  final parentPresent = spec.targets.any(
    (t) => targetKey(t.target) == parentKey,
  );
  if (child == null || !parentPresent) return false;
  return child.rules.any(
    (r) => isLiveForeignKey(r) && tableRefKey(r.foreignKey.parent) == parentKey,
  );
}

/// The cycles that still block a run: every edge of one is still a foreign
/// key that will be generated between targets of [spec].
List<pb.MockCycle> openCycles(pb.MockSpec spec, List<pb.MockCycle> cycles) => [
  for (final cycle in cycles)
    if (cycle.edges.every((e) => _edgeIsLive(spec, e))) cycle,
];

/// [spec] with the foreign key [edge] always NULL, which breaks its cycle.
pb.MockSpec breakEdgeWithNull(pb.MockSpec spec, pb.MockCycleEdge edge) =>
    _changeTarget(spec, tableRefKey(edge.child), (t) {
      for (final rule in t.rules) {
        if (isLiveForeignKey(rule) &&
            tableRefKey(rule.foreignKey.parent) == tableRefKey(edge.parent)) {
          rule.nullRatio = 1;
        }
      }
    });

pb.MockSpec setNullRatio(
  pb.MockSpec spec,
  String key,
  int index,
  double ratio,
) => _changeTarget(spec, key, (t) {
  if (index >= 0 && index < t.rules.length) t.rules[index].nullRatio = ratio;
});

int totalRows(pb.MockSpec spec) =>
    spec.targets.fold(0, (sum, t) => sum + t.rows.toInt());

/// What is wrong with [spec] that the core would reject, in words; null when
/// nothing is.
String? specProblem(pb.MockSpec spec) {
  if (spec.targets.isEmpty) return 'Choose at least one target.';
  for (final t in spec.targets) {
    if (t.rows < Int64.ONE) {
      return '${targetLabel(t.target)} needs at least one row.';
    }
  }
  return null;
}
