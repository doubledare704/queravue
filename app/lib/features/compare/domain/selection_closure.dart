import 'compare_models.dart';

class SelectionChange {
  const SelectionChange({required this.selected, this.pulledIn = const {}});

  final Set<String> selected;

  /// Ids added or removed beyond the one the user toggled.
  final Set<String> pulledIn;
}

/// Selecting a change also selects everything it depends on, transitively.
SelectionChange select(
  Map<String, SchemaChangeRow> byId,
  Set<String> current,
  Iterable<String> ids,
) {
  final result = {...current};
  final requested = ids.toSet();
  final stack = [...requested];
  while (stack.isNotEmpty) {
    final id = stack.removeLast();
    final row = byId[id];
    if (row == null || !row.isSelectable || !result.add(id)) continue;
    stack.addAll(row.dependsOn);
  }
  return SelectionChange(
    selected: result,
    pulledIn: result.difference(current).difference(requested),
  );
}

/// Deselecting a change also deselects everything that depends on it.
SelectionChange deselect(
  Map<String, SchemaChangeRow> byId,
  Set<String> current,
  Iterable<String> ids,
) {
  final result = {...current};
  final requested = ids.toSet();
  var changed = true;
  final removed = <String>{...requested};
  while (changed) {
    changed = false;
    for (final id in result) {
      if (removed.contains(id)) continue;
      final row = byId[id];
      if (row != null && row.dependsOn.any(removed.contains)) {
        removed.add(id);
        changed = true;
      }
    }
  }
  result.removeAll(removed);
  return SelectionChange(
    selected: result,
    pulledIn: removed.intersection(current).difference(requested),
  );
}

/// Selected changes that break target views and are not acknowledged yet.
List<String> unacknowledgedBreaks(
  Map<String, SchemaChangeRow> byId,
  Set<String> selected,
  Set<String> acknowledged,
) => [
  for (final id in selected)
    if ((byId[id]?.breaksAnyView ?? false) && !acknowledged.contains(id)) id,
];
