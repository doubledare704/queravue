import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../../../shared/actions/key_chord.dart';
import '../../command_palette/domain/palette_search.dart';
import '../../command_palette/presentation/command_palette.dart';
import '../../editor/application/editor_tabs.dart';
import '../application/explain_actions.dart';
import '../application/plan_controller.dart';

class ExplainMenu extends ConsumerWidget {
  const ExplainMenu({super.key, required this.tab});

  final EditorTab tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(connectionCanExplainProvider(tab.connectionId))
      ? ExplainPopup(
          onMode: (mode) => explainEditorTab(context, ref, tab, mode: mode),
        )
      : const SizedBox.shrink();
}

const _modes = [
  (explainEstimate, 'Explain', explainChord),
  (explainAnalyze, 'Explain analyze', explainAnalyzeChord),
];

class ExplainPopup extends StatelessWidget {
  const ExplainPopup({super.key, required this.onMode});

  final ValueChanged<ExplainMode> onMode;

  @override
  Widget build(BuildContext context) => PopupMenuButton<ExplainMode>(
    tooltip: 'Explain',
    icon: const Icon(Icons.analytics_outlined),
    onSelected: onMode,
    itemBuilder: (_) => [
      for (final (mode, title, chord) in _modes)
        PopupMenuItem(value: mode, child: Text('$title  ${chord.label}')),
    ],
  );
}

class ExplainDialogShortcuts extends ConsumerWidget {
  const ExplainDialogShortcuts({
    super.key,
    required this.source,
    required this.onMode,
    required this.child,
  });

  final String source;
  final ValueChanged<ExplainMode> onMode;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => CallbackShortcuts(
    bindings: {
      for (final (mode, _, chord) in _modes)
        chord.activator: () => onMode(mode),
      const KeyChord(LogicalKeyboardKey.keyK, primary: true).activator: () =>
          showCommandPalette(
            context,
            ref,
            initialQuery: '>',
            localActions: [
              for (final (mode, title, chord) in _modes)
                PaletteItem(
                  id: 'explain.local.${mode.value}',
                  title: '$title $source',
                  trailing: chord.label,
                  group: PaletteGroup.action,
                  run: (_, _) async => onMode(mode),
                ),
            ],
          ),
    },
    child: child,
  );
}
