import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/schema/data/schema_repository.dart';
import 'package:queravue/features/schema/presentation/schema_tree_view.dart';

import '../support/a11y.dart';
import '../support/fake_schema_repository.dart';

class _Session extends ConnectionSessionController {
  _Session() : super('conn1');

  @override
  ConnectionSessionState build() => const ConnectionSessionState(
    session: SessionInfo(
      id: 's1',
      product: 'PostgreSQL',
      version: '16.0',
      capabilities: {'query'},
    ),
  );
}

void main() {
  testScreenAccessibility('schema tree', (tester, theme) async {
    useWindow(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          schemaRepositoryProvider.overrideWithValue(FakeSchemaRepository()),
          connectionSessionProvider('conn1').overrideWith(_Session.new),
        ],
        child: MaterialApp(
          theme: theme,
          home: const Scaffold(
            body: Row(
              children: [
                SizedBox(
                  width: 260,
                  child: SchemaTreeView(connectionId: 'conn1'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('postgres'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('public'));
    await tester.pumpAndSettle();
  });
}
