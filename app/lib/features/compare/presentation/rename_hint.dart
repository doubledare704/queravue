import 'package:material_ui/material_ui.dart';

import '../domain/compare_models.dart';

class RenamePair {
  RenamePair(SchemaChangeRow row, SchemaChangeRow partner)
    : drop = row.dropsColumn ? row : partner,
      add = row.dropsColumn ? partner : row;

  final SchemaChangeRow drop;
  final SchemaChangeRow add;

  String get summary =>
      'Possible rename of "${drop.column}" to "${add.column}". '
      'These are two separate changes and nothing is renamed.';

  String get dropWarning =>
      'Selecting the drop discards the values in "${drop.column}".';

  String selectionText(Set<String> selected) => switch ((
    selected.contains(drop.id),
    selected.contains(add.id),
  )) {
    (true, true) =>
      'Both are selected: the migration adds "${add.column}" without '
          'the old values and drops "${drop.column}" with its values.',
    (true, false) =>
      'Only the drop is selected: "${drop.column}" and its values are removed.',
    (false, true) =>
      'Only the add is selected: "${add.column}" is added and '
          '"${drop.column}" keeps its values.',
    (false, false) => dropWarning,
  };
}

class RenameHintBadge extends StatelessWidget {
  const RenameHintBadge({super.key, required this.pair});

  final RenamePair pair;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.tertiary;
    return Tooltip(
      message: '${pair.summary} ${pair.dropWarning}',
      child: Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          border: Border.all(color: color),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          'Possible rename',
          style: TextStyle(fontSize: 11, color: color),
        ),
      ),
    );
  }
}
