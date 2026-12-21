import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/features/documents/presentation/document_tab_view.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';

import '../support/a11y.dart';
import '../support/document_harness.dart';
import '../support/fake_document_repository.dart';

void main() {
  testScreenAccessibility('Mongo documents', (tester, theme) async {
    useWindow(tester);
    final container = makeDocContainer(FakeDocumentRepository());
    final id = openUsersTab(container);
    final tab = container
        .read(editorTabsProvider)
        .tabs
        .firstWhere((t) => t.id == id);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme,
          home: Scaffold(body: DocumentTabView(tab: tab)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}
