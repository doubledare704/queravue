import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/app.dart';
import 'package:queravue/core_client/core_connection.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/editor/application/query_run.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/domain/query_models.dart';

import '../support/a11y.dart';
import '../support/fake_connections_repository.dart';
import '../support/fake_query_repository.dart';
import '../support/providers.dart';

const _connections = [
  ConnectionProfile(
    id: 'c1',
    name: 'Local PG',
    engineId: 'postgres',
    folder: 'Work',
    color: ColorTag.red,
    production: true,
  ),
  ConnectionProfile(id: 'c2', name: 'Local file', engineId: 'sqlite'),
];

class _Connected extends CoreStatusController {
  @override
  CoreStatus build() => const CoreConnected(
    CoreInfo(version: '0.1.0-dev', protocolVersion: 3, capabilities: {'query'}),
  );
}

Future<void> _pumpHome(WidgetTester tester, ThemeData theme) async {
  useWindow(tester);
  final repo = FakeQueryRepository(totalRows: 20)
    ..script = [
      const PlanEvent([TextSpanRange(0, 8)]),
      const StartedEvent(0, 'res-1'),
      const ColumnsEvent(0, fakeColumns),
      RowsEvent(0, [for (var r = 0; r < 20; r++) fakeRow(r)]),
      const SummaryEvent(
        statementIndex: 0,
        rowsAffected: 0,
        rowsSpooled: 20,
        duration: Duration(milliseconds: 12),
        notices: [],
        truncated: false,
        hasRows: true,
      ),
    ];
  final container = ProviderContainer(
    overrides: [
      ...fakeCoreOverrides(FakeConnectionsRepository(initial: _connections)),
      queryRepositoryProvider.overrideWithValue(repo),
      coreStatusProvider.overrideWith(_Connected.new),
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
  container.read(selectedConnectionProvider.notifier).select('c1');
  await tester.pumpAndSettle();
  final tab = container.read(editorTabsProvider.notifier).open('c1');
  await tester.pumpAndSettle();
  tab.controller.text = 'select 1';
  unawaited(
    container.read(queryRunProvider(tab.id).notifier).run(text: 'select 1'),
  );
  await tester.pumpAndSettle();
}

void main() {
  testScreenAccessibility(
    'connections list, editor and results grid',
    _pumpHome,
  );
}
