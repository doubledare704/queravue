import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/gen/queravue/v1/explain.pb.dart';
import '../../../shared/actions/action_registry.dart';
import '../../../shared/actions/key_chord.dart';
import '../../command_palette/domain/palette_search.dart';
import '../../command_palette/presentation/command_palette.dart';
import '../../editor/application/editor_tabs.dart';
import '../../keybindings/application/keybindings_controller.dart';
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
  (explainEstimate, 'Explain'),
  (explainAnalyze, 'Explain analyze'),
];

class ExplainPopup extends ConsumerWidget {
  const ExplainPopup({super.key, required this.onMode});

  final ValueChanged<ExplainMode> onMode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final registry = ref.watch(actionRegistryProvider);
    return PopupMenuButton<ExplainMode>(
      tooltip: 'Explain',
      icon: const Icon(Icons.analytics_outlined),
      onSelected: onMode,
      itemBuilder: (_) => [
        for (final (mode, title) in _modes)
          PopupMenuItem(
            value: mode,
            child: Text(
              [
                title,
                if (_activeChord(registry, explainActionId(mode))
                    case final chord?)
                  chord.label,
              ].join('  '),
            ),
          ),
      ],
    );
  }
}

class ExplainDialogShortcuts extends ConsumerWidget {
  const ExplainDialogShortcuts({
    super.key,
    required this.source,
    required this.onMode,
    required this.child,
  });

  final String source;
  final ValueChanged<ExplainMode>? onMode;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final run = onMode;
    final registry = ref.watch(actionRegistryProvider);
    final palette = _activeChord(registry, 'palette.open');
    return CallbackShortcuts(
      bindings: run == null
          ? const {}
          : {
              for (final (mode, _) in _modes)
                if (_activeChord(registry, explainActionId(mode))
                    case final chord?)
                  chord.activator: () => run(mode),
              if (palette != null)
                palette.activator: () => showCommandPalette(
                  context,
                  ref,
                  initialQuery: '>',
                  localActions: [
                    for (final (mode, title) in _modes)
                      PaletteItem(
                        id: explainActionId(mode),
                        title: '$title $source',
                        trailing:
                            _activeChord(
                              registry,
                              explainActionId(mode),
                            )?.label ??
                            '',
                        group: PaletteGroup.action,
                        run: (_, _) async => run(mode),
                      ),
                  ],
                ),
            },
      child: child,
    );
  }
}

KeyChord? _activeChord(ActionRegistry registry, String id) =>
    registry.isConflicted(id) ? null : registry.chordOf(id);
