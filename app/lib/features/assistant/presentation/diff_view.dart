import 'package:material_ui/material_ui.dart';

import '../domain/line_diff.dart';

/// A sliver, so a diff of a large script builds only the rows on screen.
class DiffSliver extends StatelessWidget {
  const DiffSliver({super.key, required this.lines});

  final List<DiffLine> lines;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodySmall
        ?.copyWith(fontFamily: 'monospace');
    return SliverList.builder(
      itemCount: lines.length,
      itemBuilder: (context, i) {
        final line = lines[i];
        return ColoredBox(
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
        );
      },
    );
  }
}
