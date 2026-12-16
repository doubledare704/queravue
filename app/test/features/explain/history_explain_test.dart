import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/command_palette/application/palette_items.dart';
import 'package:queravue/features/command_palette/domain/palette_search.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/explain/data/explain_repository.dart';
import 'package:queravue/features/history/data/history_repository.dart';
import 'package:queravue/features/history/domain/history_models.dart';
import 'package:queravue/features/history/presentation/history_dialog.dart';
import 'package:queravue/features/keybindings/application/keybindings_controller.dart';
import 'package:queravue/shared/actions/action_registry.dart';
import 'package:queravue/shared/actions/key_chord.dart';

import '../../support/fake_keybindings.dart';
import '../../support/fake_query_repository.dart';
import 'fake_explain_repository.dart';

class _HistoryRepository implements HistoryRepository {
  @override
  Future<HistoryPage> listHistory({
    String? connectionId,
    String? searchQuery,
    int limit = 50,
    int offset = 0,
  }) async => HistoryPage(
    items: [
      HistoryItem(
        id: 1,
        connectionId: 'history-connection',
        queryText: 'SELECT 42',
        startedAt: DateTime(2026),
        duration: Duration.zero,
        rowsAffected: 1,
      ),
    ],
    totalCount: 1,
  );

  @override
  Future<void> clearHistory([String? connectionId]) async {}
}

void main() {
  for (final viaPalette in [false, true]) {
    testWidgets(
      'history uses configured ${viaPalette ? 'palette' : 'explain'} shortcut from the search field',
      (tester) async {
        final repository = FakeExplainRepository();
        final overrides = const KeybindingOverrides()
            .setChord('explain.estimate', const KeyChord(LogicalKeyboardKey.f8))
            .setChord('palette.open', const KeyChord(LogicalKeyboardKey.f9));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              keybindingsProvider.overrideWith(
                () => FakeKeybindings(overrides),
              ),
              historyRepositoryProvider.overrideWithValue(_HistoryRepository()),
              connectionCapabilitiesProvider('history-connection')
                  .overrideWithValue({'explain', 'execute'}),
              queryRepositoryProvider.overrideWithValue(FakeQueryRepository()),
              explainRepositoryProvider.overrideWithValue(repository),
              paletteItemsProvider.overrideWithValue([
                PaletteItem(
                  id: 'explain.estimate',
                  title: 'Explain background tab',
                  group: PaletteGroup.action,
                  run: (_, _) async => fail('The background tab action ran'),
                ),
              ]),
            ],
            child: MaterialApp(
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => const HistoryDialog(),
                    ),
                    child: const Text('Open history'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open history'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('history-search-input')));
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.f7);
        expect(repository.requests, isEmpty);
        if (viaPalette) {
          await tester.sendKeyEvent(LogicalKeyboardKey.f9);
          await tester.pumpAndSettle();
          expect(find.text('Explain background tab'), findsNothing);
          await tester.tap(find.text('Explain history statement'));
        } else {
          await tester.sendKeyEvent(LogicalKeyboardKey.f8);
        }
        await tester.pumpAndSettle();
        expect(repository.requests.single.target.sql.text, 'SELECT 42');
        expect(find.byType(HistoryDialog), findsNothing);
      },
    );
  }
}
