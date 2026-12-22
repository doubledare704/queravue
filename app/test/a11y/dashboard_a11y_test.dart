import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/app.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/dashboard/data/dashboard_repository.dart';
import 'package:queravue/features/dashboard/data/fake_dashboard_repository.dart';
import 'package:queravue/features/dashboard/domain/dashboard_models.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/schema/data/schema_repository.dart';
import 'package:queravue/features/shell/data/shell_repository.dart';
import 'package:queravue/features/workspace/data/workspace_repository.dart';

import '../support/a11y.dart';
import '../support/fake_connections_repository.dart';
import '../support/fake_query_repository.dart';
import '../support/fake_task_manager.dart';
import '../support/providers.dart';
import '../support/shell_workspace_fakes.dart';

const _path = 'boards/sales.qvdash.json';

void main() {
  testScreenAccessibility('dashboard tab', (tester, theme) async {
    useWindow(tester);
    final dashboards = FakeDashboardRepository()
      ..connectionEngines['c2'] = 'postgres'
      ..putDashboard(
        'ws',
        _path,
        Dashboard(
          title: 'Sales',
          tiles: [
            DashboardTile(
              id: 'orders',
              title: 'Orders',
              source: TileSource(
                connection: 'c2',
                query: const InlineQuerySource('select 1 as value'),
              ),
              layout: const TileLayout(x: 0, y: 0, w: 6, h: 3),
            ),
          ],
        ),
      );
    TaskStatusStub.initial = connectedWith({'query', 'dashboards'});
    final container = ProviderContainer(
      overrides: [
        ...fakeCoreOverrides(
          FakeConnectionsRepository(
            initial: const [
              ConnectionProfile(id: 'c2', name: 'Pg', engineId: 'postgres'),
            ],
          ),
        ),
        shellRepositoryProvider.overrideWithValue(FakeShellRepository()),
        workspaceRepositoryProvider.overrideWithValue(
          FakeWorkspaceRepository(files: {_path: '{}'}),
        ),
        queryRepositoryProvider.overrideWithValue(FakeQueryRepository()),
        schemaRepositoryProvider.overrideWithValue(EmptySchemaRepository()),
        coreStatusProvider.overrideWith(TaskStatusStub.new),
        dashboardRepositoryProvider.overrideWithValue(dashboards),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: theme, home: const HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();
    container.read(selectedConnectionProvider.notifier).select('c2');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Workspace'));
    await tester.pumpAndSettle();
    for (final row in ['boards', _path]) {
      await tester.tap(find.byKey(Key('ws-row-$row')));
      await tester.pumpAndSettle();
    }
  });
}
