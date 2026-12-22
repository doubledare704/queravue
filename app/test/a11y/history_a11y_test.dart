import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/features/history/data/history_repository.dart';
import 'package:queravue/features/history/domain/history_models.dart';
import 'package:queravue/features/history/presentation/history_dialog.dart';

import '../support/a11y.dart';

class _History implements HistoryRepository {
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
        connectionId: 'c1',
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
  testScreenAccessibility('query history', (tester, theme) async {
    useWindow(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [historyRepositoryProvider.overrideWithValue(_History())],
        child: MaterialApp(
          theme: theme,
          home: dialogLauncher((_) => const HistoryDialog()),
        ),
      ),
    );
    await openDialog(tester);
  });
}
