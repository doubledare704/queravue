import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/features/command_palette/application/palette_items.dart';
import 'package:queravue/features/command_palette/domain/palette_search.dart';
import 'package:queravue/features/command_palette/presentation/command_palette.dart';
import 'package:queravue/features/workspace/data/workspace_repository.dart';

import '../support/a11y.dart';
import '../support/shell_workspace_fakes.dart';

PaletteItem _item(String title, {String? shortcut, bool enabled = true}) =>
    PaletteItem(
      id: 'action.$title',
      title: title,
      group: PaletteGroup.action,
      trailing: shortcut ?? '',
      enabled: enabled,
      run: (_, _) async {},
    );

void main() {
  testScreenAccessibility('command palette', (tester, theme) async {
    useWindow(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          paletteItemsProvider.overrideWithValue([
            _item('New query tab', shortcut: '⌘T'),
            _item('Run statement', shortcut: '⌘↵'),
            _item('Close query tab', enabled: false),
          ]),
          workspaceRepositoryProvider.overrideWithValue(
            FakeWorkspaceRepository(),
          ),
        ],
        child: MaterialApp(
          theme: theme,
          home: dialogLauncher((_) => const CommandPalette()),
        ),
      ),
    );
    await openDialog(tester);
  });
}
