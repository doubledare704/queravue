import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/app.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/assistant/application/assistant_panel_controller.dart';
import 'package:queravue/features/assistant/application/assistant_providers_controller.dart';
import 'package:queravue/features/assistant/data/assistant_repository.dart';
import 'package:queravue/features/assistant/domain/assistant_models.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/editor/application/query_run.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/explain/application/plan_controller.dart';

import 'support/settle.dart';

String _env(String key, String fallback) =>
    Platform.environment[key] ?? fallback;

final _pgHost = _env('PG_HOST', '127.0.0.1');
final _pgUser = _env('PG_USER', 'queravue');
const _rowValues = ['alice@example.com', 'Alice Smith', 'bob@example.com'];

class _FakeProvider {
  _FakeProvider._(this._server);

  final HttpServer _server;
  final replies = <Map<String, String>>[];
  final bodies = <String>[];

  static Future<_FakeProvider> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final fake = _FakeProvider._(server);
    server.listen(fake._serve);
    return fake;
  }

  String get baseUrl => 'http://127.0.0.1:${_server.port}/v1';

  Future<void> _serve(HttpRequest request) async {
    final body = await utf8.decodeStream(request);
    bodies.add(body);
    final reply = replies.isEmpty ? <String, String>{} : replies.removeAt(0);
    request.response.headers.contentType = ContentType('text', 'event-stream');
    final chunk = jsonEncode({
      'choices': [
        {
          'delta': {'content': jsonEncode(reply)},
        },
      ],
    });
    request.response.write('data: $chunk\n\n');
    request.response.write(
      'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n'
      'data: [DONE]\n\n',
    );
    await request.response.close();
  }

  Future<void> close() => _server.close(force: true);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'assistant: ask lands as a diff, fix from the banner, explain a plan, '
    'nothing leaves the schema, production refused by core',
    timeout: const Timeout(Duration(minutes: 4)),
    (tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final fake = await tester.runAsync(_FakeProvider.start) as _FakeProvider;
      addTearDown(fake.close);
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
      Future<ConnectionProfile> save(String name, {required bool production}) =>
          connections.create(
            ConnectionProfile(
              name: name,
              engineId: 'postgres',
              production: production,
              params: {
                'host': _pgHost,
                'port': _env('PG_PORT', '5432'),
                'database': _env('PG_DB', 'queravue'),
                'user': _pgUser,
                'sslmode': 'disable',
              },
            ),
            password: _env('PG_PASSWORD', 'queravue'),
          );
      final dev = await save('e2e assistant dev', production: false);
      final prod = await save('e2e assistant prod', production: true);
      addTearDown(() => connections.delete(dev.id));
      addTearDown(() => connections.delete(prod.id));
      await container.read(connectionsControllerProvider.notifier).reload();
      container.read(selectedConnectionProvider.notifier).select(dev.id);
      final devSession = await tester.runAsync(
        () => container
            .read(connectionSessionProvider(dev.id).notifier)
            .connect(),
      );
      expect(devSession, isNotNull);

      await tester.runAsync(
        () => container
            .read(assistantRepositoryProvider)
            .saveProvider(
              AssistantProviderConfig(
                name: 'fake',
                kind: ProviderKind.openAiCompatible,
                baseUrl: fake.baseUrl,
                model: 'fake-model',
              ),
              apiKey: 'sk-fake',
            ),
      );
      container.invalidate(assistantProvidersProvider);

      container.read(editorTabsProvider.notifier).openQueryWithSql(dev.id, '');
      await settle(tester);
      final tab = container.read(editorTabsProvider).activeFor(dev.id)!;
      QueryRunState run() => container.read(queryRunProvider(tab.id));

      Future<void> waitReply(String what) => pumpUntilServer(
        tester,
        what,
        () async =>
            container.read(assistantPanelProvider(tab.id)).reply != null,
      );

      await tapAndSettle(tester, find.byKey(const Key('assistant-toggle')));
      expect(find.byKey(const Key('assistant-panel')), findsOneWidget);

      const generated =
          'SELECT customer_id, count(*) FROM orders GROUP BY customer_id';
      fake.replies.add({
        'sql': generated,
        'explanation': 'Orders per customer.',
      });
      await tester.enterText(
        find.byKey(const Key('assistant-prompt')),
        'orders per customer',
      );
      await tapAndSettle(tester, find.byKey(const Key('assistant-ask')));
      await waitReply('generated reply');
      await settle(tester);
      expect(find.byKey(const Key('assistant-diff')), findsOneWidget);
      expect(find.text('Orders per customer.'), findsOneWidget);
      expect(tab.controller.text, isEmpty);
      expect(run().phase, RunPhase.idle);

      await tapAndSettle(tester, find.byKey(const Key('assistant-accept')));
      expect(tab.controller.text, generated);
      expect(run().phase, RunPhase.idle);

      tab.controller.text = 'SELEC * FROM orders';
      await tester.runAsync(
        () => container
            .read(queryRunProvider(tab.id).notifier)
            .run(text: tab.controller.text, mode: ExecuteMode.all),
      );
      await settle(tester);
      expect(run().phase, RunPhase.failed);
      const fixed = 'SELECT * FROM orders';
      fake.replies.add({'sql': fixed, 'explanation': 'SELECT was misspelled.'});
      await tapAndSettle(
        tester,
        find.byKey(const Key('assistant-fix-from-banner')),
      );
      await waitReply('fix reply');
      await settle(tester);
      expect(find.byKey(const Key('assistant-diff')), findsOneWidget);
      expect(tab.controller.text, 'SELEC * FROM orders');
      await tapAndSettle(tester, find.byKey(const Key('assistant-accept')));
      expect(tab.controller.text, fixed);

      await tapAndSettle(tester, find.byTooltip('Explain'));
      await tester.tap(find.textContaining('Explain  '));
      final planTab = container.read(editorTabsProvider).activeFor(dev.id)!;
      expect(planTab.isPlan, isTrue);
      await pumpUntilServer(
        tester,
        'estimated plan',
        () async =>
            container.read(planControllerProvider(planTab.id)).plan != null,
      );
      await settle(tester);
      fake.replies.add({'explanation': 'It reads every row of orders.'});
      await tapAndSettle(
        tester,
        find.byKey(const Key('plan-assistant-explain')),
      );
      await pumpUntilServer(
        tester,
        'plan explanation',
        () async =>
            container.read(assistantPanelProvider(planTab.id)).reply != null,
      );
      await settle(tester);
      expect(find.text('It reads every row of orders.'), findsOneWidget);

      expect(fake.bodies, hasLength(3));
      for (final body in fake.bodies) {
        expect(body, contains('orders'));
        for (final canary in [..._rowValues, _pgHost, _pgUser]) {
          expect(body, isNot(contains(canary)), reason: 'sent $canary');
        }
      }

      final prodSession = await tester.runAsync(
        () => container
            .read(connectionSessionProvider(prod.id).notifier)
            .connect(),
      );
      final providerId = (await tester.runAsync(
        () => container.read(assistantRepositoryProvider).listProviders(),
      ))!.single.id;
      final ask = AssistantAsk(
        providerId: providerId,
        task: AssistantTaskKind.generateQuery,
        sessionId: prodSession!.id,
        prompt: 'anything',
      );
      final repo = container.read(assistantRepositoryProvider);
      await tester.runAsync(() async {
        await expectLater(
          repo.generate(ask).drain<void>(),
          throwsA(
            isA<AssistantFailure>().having(
              (e) => e.message,
              'message',
              contains('production'),
            ),
          ),
        );
        await expectLater(
          repo.previewContext(ask),
          throwsA(isA<AssistantFailure>()),
        );
      });
      expect(fake.bodies, hasLength(3));
    },
  );
}
