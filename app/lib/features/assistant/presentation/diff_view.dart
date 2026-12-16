import 'package:flutter/material.dart';

import '../domain/line_diff.dart';

class DiffView extends StatelessWidget {
  const DiffView({super.key, required this.before, required this.after});

  final String before;
  final String after;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(fontFamily: 'monospace');
    return Container(
      key: const Key('assistant-diff'),
      color: cs.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final line in lineDiff(before, after))
            ColoredBox(
              color: switch (line.kind) {
                DiffKind.same => Colors.transparent,
                DiffKind.removed => cs.errorContainer,
                DiffKind.added => cs.primaryContainer,
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  '${switch (line.kind) {
                    DiffKind.same => '  ',
                    DiffKind.removed => '- ',
                    DiffKind.added => '+ ',
                  }}${line.text}',
                  style: style,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
