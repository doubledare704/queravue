import 'package:flutter/material.dart';

import '../domain/compare_models.dart';

String renameHintText(SchemaChangeRow partner) =>
    'Possible rename, paired with "${partner.summary}". '
    'The migration still drops and adds the column, so its values are not kept.';

class RenameHintBadge extends StatelessWidget {
  const RenameHintBadge({super.key, required this.partner});

  final SchemaChangeRow partner;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.tertiary;
    return Tooltip(
      message: renameHintText(partner),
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
