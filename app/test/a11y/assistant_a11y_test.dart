import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/core_client/core_connection.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/assistant/data/assistant_repository.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/presentation/query_tab_view.dart';

import '../support/a11y.dart';
import '../support/fake_assistant.dart';
import '../support/fake_connections_repository.dart';
import '../support/fake_query_repository.dart';
import '../support/providers.dart';

class _Status extends CoreStatusController {
  @override
  CoreStatus build() => const CoreConnected(
    CoreInfo(
      version: '0.1.0-dev',
      protocolVersion: 19,
      capabilities: {'assistant'},
    ),
  );
}

void main() {
  testScreenAccessibility('assistant panel', (tester, theme) async {
    useWindow(tester);
    final container = ProviderContainer(
      overrides: [
        ...fakeCoreOverrides(
          FakeConnectionsRepository(
            initial: const [
              ConnectionProfile(id: 'dev', name: 'dev', engineId: 'postgres'),
            ],
          ),
        ),
        assistantRepositoryProvider.overrideWithValue(
          FakeAssistantRepository(),
        ),
        queryRepositoryProvider.overrideWithValue(FakeQueryRepository()),
        coreStatusProvider.overrideWith(_Status.new),
      ],
    );
    addTearDown(container.dispose);
    final tab = container.read(editorTabsProvider.notifier).open('dev');
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme,
          home: Scaffold(body: QueryTabView(tab: tab)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant-toggle')));
    await tester.pumpAndSettle();
  });
}
