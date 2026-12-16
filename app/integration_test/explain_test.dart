import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/app.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/explain/application/plan_controller.dart';
import 'package:queravue/features/explain/presentation/plan_tree.dart';

import 'support/settle.dart';

String _env(String key, String fallback) =>
    Platform.environment[key] ?? fallback;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  for (final postgres in [false, true]) {
    testWidgets(
      postgres
          ? 'PostgreSQL estimates and analyzes through the plan tab'
          : 'SQLite offers an estimated plan through the SQL editor',
      timeout: const Timeout(Duration(minutes: 3)),
      (tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);

        final dir = Directory.systemTemp.createTempSync('qv_explain_e2e');
        addTearDown(() => dir.deleteSync(recursive: true));
        final container = ProviderContainer();
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const QueravueApp(),
          ),
        );
        await pumpUntilServer(
          tester,
          'core connected',
          () async => container.read(coreStatusProvider) is CoreConnected,
        );
        await container.read(connectionsControllerProvider.future);
        final connections = container.read(connectionsRepositoryProvider);
        final saved = await connections.create(
          ConnectionProfile(
            name: postgres ? 'e2e explain postgres' : 'e2e explain sqlite',
            engineId: postgres ? 'postgres' : 'sqlite',
            production: postgres,
            params: postgres
                ? {
                    'host': _env('PG_HOST', '127.0.0.1'),
                    'port': _env('PG_PORT', '5432'),
                    'database': _env('PG_DB', 'queravue'),
                    'user': _env('PG_USER', 'queravue'),
                    'sslmode': 'disable',
                  }
                : {
                    'path': '${dir.path}/explain.db',
                    'create_if_missing': 'true',
                  },
          ),
          password: postgres ? _env('PG_PASSWORD', 'queravue') : null,
        );
        addTearDown(() => connections.delete(saved.id));
        await container.read(connectionsControllerProvider.notifier).reload();
        container.read(selectedConnectionProvider.notifier).select(saved.id);
        final session = await tester.runAsync(
          () => container
              .read(connectionSessionProvider(saved.id).notifier)
              .connect(),
        );
        expect(session?.capabilities, contains('explain'));

        container
            .read(editorTabsProvider.notifier)
            .openQueryWithSql(saved.id, 'SELECT 42');
        await settle(tester);
        await tapAndSettle(tester, find.byTooltip('Explain'));
        await tester.tap(find.textContaining('Explain  '));
        final tab = container.read(editorTabsProvider).activeFor(saved.id)!;
        expect(tab.isPlan, isTrue);
        final provider = planControllerProvider(tab.id);
        await pumpUntilServer(
          tester,
          'estimated plan',
          () async => !container.read(provider).busy,
        );
        final estimate = container.read(provider);
        expect(estimate.problem, isNull);
        expect(estimate.plan?.plan.mode, explainEstimate);
        expect(estimate.plan?.plan.root.label, isNotEmpty);
        await settle(tester);
        expect(find.byType(PlanTree), findsOneWidget);

        if (!postgres) {
          expect(estimate.modes, [explainEstimate]);
          expect(find.text('Analyze'), findsNothing);
          return;
        }

        await tester.tap(find.text('Analyze'));
        await pumpUntilServer(
          tester,
          'production confirmation',
          () async => !container.read(provider).busy,
        );
        await settle(tester);
        expect(find.text('Confirm Analyze'), findsOneWidget);
        expect(find.text('SELECT 42'), findsOneWidget);
        expect(find.textContaining('production connection'), findsOneWidget);
        await tester.tap(find.text('Run Analyze'));
        await pumpUntilServer(
          tester,
          'analyzed plan',
          () async => !container.read(provider).busy,
        );
        final analyzed = container.read(provider);
        expect(analyzed.problem, isNull);
        expect(analyzed.plan?.plan.mode, explainAnalyze);
        expect(analyzed.plan?.plan.root.actualRows, 1);
        await settle(tester);
        expect(find.byType(PlanTree), findsOneWidget);
      },
    );
  }
}
