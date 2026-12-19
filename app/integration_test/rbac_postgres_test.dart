// End-to-end: users and roles against the docker PostgreSQL and the real core.
//
//   make db-up
//   make test-e2e-rbac
//
// Creates a role through the editor (preview, then apply), finds it in the
// list, drops it, and checks it is gone. Connection settings: PG_HOST,
// PG_PORT, PG_DB, PG_USER, PG_PASSWORD (defaults match dev/docker-compose.yml).
//
// Skipped until PR 4 (RbacService) is merged: the core on main still answers
// every RbacService call with UNSUPPORTED. Set rbacServiceMerged to true then.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/app.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/domain/query_models.dart';

const rbacServiceMerged = false;

const _role = 'qv_e2e_role';

String _env(String k, String d) => Platform.environment[k] ?? d;

Future<void> _pumpUntil(
  WidgetTester tester,
  String what,
  bool Function() done, {
  Duration timeout = const Duration(seconds: 30),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    await tester.pump(const Duration(milliseconds: 50));
    if (done()) return;
  }
  fail('timed out waiting for $what');
}

bool _present(Key key) => find.byKey(key).evaluate().isNotEmpty;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'PostgreSQL: create a role, find it, drop it',
    skip: !rbacServiceMerged,
    timeout: const Timeout(Duration(minutes: 3)),
    (tester) async {
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const QueravueApp(),
        ),
      );
      await _pumpUntil(
        tester,
        'core connected',
        () => container.read(coreStatusProvider) is CoreConnected,
      );
      await container.read(connectionsControllerProvider.future);

      final connections = container.read(connectionsRepositoryProvider);
      final saved = await connections.create(
        ConnectionProfile(
          name: 'e2e rbac postgres',
          engineId: 'postgres',
          params: {
            'host': _env('PG_HOST', '127.0.0.1'),
            'port': _env('PG_PORT', '5432'),
            'database': _env('PG_DB', 'queravue'),
            'user': _env('PG_USER', 'queravue'),
            'sslmode': 'disable',
          },
        ),
        password: _env('PG_PASSWORD', 'queravue'),
      );
      addTearDown(() async {
        try {
          await connections.delete(saved.id);
        } catch (_) {}
      });
      await container.read(connectionsControllerProvider.notifier).reload();
      container.read(selectedConnectionProvider.notifier).select(saved.id);
      await tester.pumpAndSettle();

      final session = await tester.runAsync(
        () => container
            .read(connectionSessionProvider(saved.id).notifier)
            .connect(),
      );
      expect(session, isNotNull, reason: 'is the dev PostgreSQL up?');
      addTearDown(() async {
        try {
          await container
              .read(queryRepositoryProvider)
              .execute(
                ExecuteRequest(
                  sessionId: session!.id,
                  text: 'DROP ROLE IF EXISTS $_role',
                ),
              )
              .toList();
        } catch (_) {}
      });

      container.read(editorTabsProvider.notifier).openRbac(saved.id);
      await _pumpUntil(
        tester,
        'principals listed',
        () =>
            _present(const Key('rbac-search')) &&
            !_present(const Key('rbac-failure')),
      );

      await tester.tap(find.byKey(const Key('rbac-new-role')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('rbac-name')), _role);
      await tester.pump();
      await tester.tap(find.byKey(const Key('rbac-preview')));
      await _pumpUntil(
        tester,
        'preview',
        () => _present(const Key('rbac-script')),
      );
      expect(
        (find.byKey(const Key('rbac-script')).evaluate().single.widget
                as SelectableText)
            .data,
        contains(_role),
      );
      await tester.tap(find.byKey(const Key('rbac-apply')));
      await _pumpUntil(
        tester,
        'editor closed',
        () => !_present(const Key('rbac-editor')),
      );

      await tester.enterText(find.byKey(const Key('rbac-search')), _role);
      await _pumpUntil(
        tester,
        'role listed',
        () => _present(const Key('rbac-row-$_role')),
      );

      await tester.tap(find.byKey(const Key('rbac-row-$_role')));
      await _pumpUntil(
        tester,
        'detail',
        () => _present(const Key('rbac-action-Drop')),
      );
      await tester.tap(find.byKey(const Key('rbac-action-Drop')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-preview')));
      await _pumpUntil(
        tester,
        'drop preview',
        () => _present(const Key('rbac-script')),
      );
      await tester.tap(find.byKey(const Key('rbac-apply')));
      await _pumpUntil(
        tester,
        'role gone',
        () => !_present(const Key('rbac-row-$_role')),
      );
    },
  );
}
