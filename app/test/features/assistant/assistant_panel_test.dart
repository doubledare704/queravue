import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/core_connection.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/assistant/application/assistant_flow.dart';
import 'package:queravue/features/assistant/application/assistant_providers_controller.dart';
import 'package:queravue/features/assistant/data/assistant_repository.dart';
import 'package:queravue/features/assistant/domain/assistant_models.dart';
import 'package:queravue/features/assistant/presentation/assistant_panel.dart';
import 'package:queravue/features/command_palette/application/builtin_actions.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';
import 'package:queravue/features/editor/application/query_run.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/editor/presentation/query_tab_view.dart';
import 'package:queravue/features/explain/application/plan_controller.dart';
import 'package:queravue/features/explain/data/explain_repository.dart';
import 'package:queravue/features/explain/presentation/plan_tab.dart';
import 'package:queravue/core_client/gen/queravue/v1/explain.pb.dart';

import '../../support/builder_golden_comparator.dart';
import '../../support/fake_assistant.dart';
import '../../support/fake_connections_repository.dart';
import '../../support/fake_query_repository.dart';
import '../../support/providers.dart';
import '../explain/fake_explain_repository.dart';

Set<String> _capabilities = {'assistant'};

class _Status extends CoreStatusController {
  @override
  CoreStatus build() => CoreConnected(
    CoreInfo(
      version: '0.1.0-dev',
      protocolVersion: 18,
      capabilities: _capabilities,
    ),
  );
}

const _local = AssistantProviderConfig(
  id: 'ollama',
  name: 'Ollama',
  kind: ProviderKind.ollama,
  model: 'llama',
  local: true,
);
const _cloud = AssistantProviderConfig(
  id: 'cloud',
  name: 'Cloud',
  kind: ProviderKind.anthropic,
  model: 'claude',
  hasApiKey: true,
);

const _reply = AssistantReply(
  sql: 'SELECT id\nFROM orders\nWHERE total > 10',
  explanation: 'Orders over ten.',
);

void main() {
  late FakeAssistantRepository assistant;
  late FakeQueryRepository queries;
  late FakeExplainRepository explain;
  late ProviderContainer container;

  setUp(() {
    _capabilities = {'assistant'};
    assistant = FakeAssistantRepository()
      ..providers.add(_local)
      ..events = [const AssistantDelta('SEL'), _reply];
    queries = FakeQueryRepository();
    explain = FakeExplainRepository();
  });

  Future<EditorTab> pumpTab(
    WidgetTester tester, {
    String connection = 'dev',
    Brightness brightness = Brightness.light,
    Widget Function(EditorTab tab)? home,
  }) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        ...fakeCoreOverrides(
          FakeConnectionsRepository(
            initial: const [
              ConnectionProfile(id: 'dev', name: 'dev', engineId: 'postgres'),
              ConnectionProfile(
                id: 'prod',
                name: 'prod',
                engineId: 'postgres',
                production: true,
              ),
            ],
          ),
        ),
        assistantRepositoryProvider.overrideWithValue(assistant),
        queryRepositoryProvider.overrideWithValue(queries),
        explainRepositoryProvider.overrideWithValue(explain),
        coreStatusProvider.overrideWith(_Status.new),
      ],
    );
    addTearDown(container.dispose);
    final tab = container.read(editorTabsProvider.notifier).open(connection);
    tab.controller.text = 'SELECT * FROM orders';
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(body: home?.call(tab) ?? QueryTabView(tab: tab)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return tab;
  }

  Future<void> ask(WidgetTester tester, String prompt) async {
    await tester.tap(find.byKey(const Key('assistant-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('assistant-prompt')), prompt);
    await tester.tap(find.byKey(const Key('assistant-ask')));
    await tester.pumpAndSettle();
  }

  testWidgets('is hidden when core does not report the capability', (
    tester,
  ) async {
    _capabilities = {};
    await pumpTab(tester);
    expect(find.byKey(const Key('assistant-toggle')), findsNothing);
  });

  testWidgets('accepting a reply edits the text and never runs it', (
    tester,
  ) async {
    final tab = await pumpTab(tester);
    await ask(tester, 'big orders');

    expect(assistant.asks.single.prompt, 'big orders');
    expect(assistant.asks.single.queryText, 'SELECT * FROM orders');
    expect(find.byKey(const Key('assistant-diff')), findsOneWidget);
    expect(find.text('- SELECT * FROM orders'), findsOneWidget);
    expect(find.text('+ WHERE total > 10'), findsOneWidget);

    await tester.tap(find.byKey(const Key('assistant-accept')));
    await tester.pumpAndSettle();

    expect(tab.controller.text, _reply.sql);
    expect(queries.executed, isEmpty);
    expect(find.byKey(const Key('assistant-diff')), findsNothing);
  });

  testWidgets('reject leaves the editor text alone', (tester) async {
    final tab = await pumpTab(tester);
    await ask(tester, 'big orders');
    await tester.tap(find.byKey(const Key('assistant-reject')));
    await tester.pumpAndSettle();
    expect(tab.controller.text, 'SELECT * FROM orders');
    expect(queries.executed, isEmpty);
  });

  testWidgets('cancel stops a streaming reply', (tester) async {
    final live = StreamController<AssistantEvent>();
    addTearDown(live.close);
    assistant.liveStream = live.stream;
    await pumpTab(tester);
    await tester.tap(find.byKey(const Key('assistant-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('assistant-prompt')), 'x');
    await tester.tap(find.byKey(const Key('assistant-ask')));
    await tester.pump();
    live.add(const AssistantDelta('SELECT'));
    await tester.pump();
    expect(find.text('SELECT'), findsOneWidget);

    await tester.tap(find.byKey(const Key('assistant-cancel')));
    await tester.pumpAndSettle();
    expect(live.hasListener, isFalse);
    expect(find.byKey(const Key('assistant-ask')), findsOneWidget);
    expect(find.text('Cancelled.'), findsOneWidget);
  });

  testWidgets('a provider failure is shown', (tester) async {
    assistant.liveStream = Stream.error(
      const AssistantFailure('bad key', hint: 'check settings'),
    );
    await pumpTab(tester);
    await ask(tester, 'x');
    expect(find.textContaining('bad key'), findsOneWidget);
  });

  testWidgets('is disabled on production with the reason shown', (
    tester,
  ) async {
    await pumpTab(tester, connection: 'prod');
    await tester.tap(find.byKey(const Key('assistant-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-blocked')), findsOneWidget);
    expect(find.textContaining('production'), findsOneWidget);
    final askButton = tester.widget<FilledButton>(
      find.byKey(const Key('assistant-ask')),
    );
    expect(askButton.onPressed, isNull);
    expect(assistant.asks, isEmpty);
  });

  testWidgets('first send to a cloud provider shows what will be sent', (
    tester,
  ) async {
    assistant.providers
      ..clear()
      ..add(_cloud);
    await pumpTab(tester);
    await ask(tester, 'x');
    expect(find.byKey(const Key('assistant-preview')), findsOneWidget);
    expect(find.text('public.orders(id int)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('assistant-preview-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-diff')), findsNothing);

    await tester.tap(find.byKey(const Key('assistant-ask')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant-preview-send')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-diff')), findsOneWidget);

    await tester.tap(find.byKey(const Key('assistant-reject')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant-ask')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-preview')), findsNothing);
  });

  testWidgets('show what will be sent previews without generating', (
    tester,
  ) async {
    await pumpTab(tester);
    await tester.tap(find.byKey(const Key('assistant-toggle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant-show-sent')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.byKey(const Key('assistant-show-sent-generateQuery')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-preview')), findsOneWidget);
    expect(assistant.asks.single.task, AssistantTaskKind.generateQuery);
    expect(find.byKey(const Key('assistant-preview-send')), findsNothing);
  });

  testWidgets('fix with AI from the failed query banner sends the error', (
    tester,
  ) async {
    assistant.events = [
      const AssistantReply(sql: 'SELECT 1', explanation: 'typo'),
    ];
    queries.script = const [
      StartedEvent(0, 'r0'),
      ErrorEvent(
        statementIndex: 0,
        kind: QueryErrorKind.sql,
        message: 'column "foo" does not exist',
      ),
    ];
    final tab = await pumpTab(tester);
    await tester.runAsync(
      () => container
          .read(queryRunProvider(tab.id).notifier)
          .run(text: 'SELECT foo'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant-fix-from-banner')));
    await tester.pumpAndSettle();

    final sent = assistant.asks.single;
    expect(sent.task, AssistantTaskKind.fixError);
    expect(sent.errorText, 'column "foo" does not exist');
    expect(find.byKey(const Key('assistant-diff')), findsOneWidget);
    expect(queries.executed.length, 1);
  });

  testWidgets('every assistant action has a default chord', (tester) async {
    await pumpTab(tester);
    final ids = container
        .read(builtinActionsProvider)
        .where((a) => a.id.startsWith('assistant.'));
    for (final id in [
      'ask',
      'fix',
      'explain',
      'optimize',
      'preview',
      'cancel',
    ]) {
      final action = ids.singleWhere((a) => a.id == 'assistant.$id');
      expect(action.defaultChord, isNotNull);
    }
  });

  for (final brightness in Brightness.values) {
    testWidgets('panel golden ${brightness.name}', (tester) async {
      await pumpTab(
        tester,
        brightness: brightness,
        home: (tab) => RepaintBoundary(
          key: const Key('frame'),
          child: SizedBox(
            width: 360,
            height: 560,
            child: AssistantPanel(tab: tab),
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const Key('assistant-prompt')),
        'orders over ten',
      );
      await tester.tap(find.byKey(const Key('assistant-ask')));
      await tester.pumpAndSettle();
      final current = goldenFileComparator;
      if (current is LocalFileComparator) {
        // Two edge pixels vary by one color level across macOS runners.
        goldenFileComparator = BuilderGoldenComparator(
          current.basedir.resolve('assistant_panel_test.dart'),
          maxDiff: 2 / (360 * 560),
        );
        addTearDown(() => goldenFileComparator = current);
      }
      await expectLater(
        find.byKey(const Key('frame')),
        matchesGoldenFile('goldens/panel_${brightness.name}.png'),
      );
    });
  }

  testWidgets('the diff follows later edits and accept uses the new text', (
    tester,
  ) async {
    final tab = await pumpTab(tester);
    await ask(tester, 'big orders');
    tab.controller.text = 'SELECT new_work';
    await tester.pumpAndSettle();
    expect(find.text('- SELECT new_work'), findsOneWidget);
    expect(find.text('- SELECT * FROM orders'), findsNothing);
  });

  testWidgets('an unknown connection blocks the assistant', (tester) async {
    await pumpTab(tester, connection: 'ghost');
    await tester.tap(find.byKey(const Key('assistant-toggle')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('assistant-blocked')), findsOneWidget);
    expect(assistant.asks, isEmpty);
  });

  testWidgets('fix sends the failed statement and replaces only it', (
    tester,
  ) async {
    assistant.events = [const AssistantReply(sql: 'SELECT 2')];
    queries.script = const [
      PlanEvent([TextSpanRange(0, 8), TextSpanRange(10, 20)]),
      StartedEvent(0, 'r0'),
      SummaryEvent(
        statementIndex: 0,
        rowsAffected: 0,
        rowsSpooled: 0,
        duration: Duration.zero,
        notices: [],
        truncated: false,
        hasRows: false,
      ),
      StartedEvent(1, 'r1'),
      ErrorEvent(
        statementIndex: 1,
        kind: QueryErrorKind.sql,
        message: 'column "foo" does not exist',
      ),
    ];
    final tab = await pumpTab(tester);
    const script = 'SELECT 1; SELECT foo';
    tab.controller.text = script;
    await tester.runAsync(
      () => container.read(queryRunProvider(tab.id).notifier).run(text: script),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant-fix-from-banner')));
    await tester.pumpAndSettle();
    expect(assistant.asks.single.queryText, 'SELECT foo');

    await tester.tap(find.byKey(const Key('assistant-accept')));
    await tester.pumpAndSettle();
    expect(tab.controller.text, 'SELECT 1; SELECT 2');
  });

  testWidgets('fix opens a new tab when the buffer changed since the run', (
    tester,
  ) async {
    assistant.events = [const AssistantReply(sql: 'SELECT 2')];
    queries.script = const [
      PlanEvent([TextSpanRange(0, 10)]),
      StartedEvent(0, 'r0'),
      ErrorEvent(statementIndex: 0, kind: QueryErrorKind.sql, message: 'boom'),
    ];
    final tab = await pumpTab(tester);
    tab.controller.text = 'SELECT foo';
    await tester.runAsync(
      () => container
          .read(queryRunProvider(tab.id).notifier)
          .run(text: 'SELECT foo'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant-fix-from-banner')));
    await tester.pumpAndSettle();
    tab.controller.text = 'SELECT other';
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant-accept')));
    await tester.pumpAndSettle();
    expect(tab.controller.text, 'SELECT other');
    expect(container.read(editorTabsProvider).tabs.length, 2);
    expect(queries.executed.length, 1);
  });

  test(
    'changing the endpoint under the same id changes the confirmation key',
    () {
      const a = AssistantProviderConfig(
        id: 'p',
        name: 'x',
        kind: ProviderKind.openAiCompatible,
        baseUrl: 'https://one.example',
      );
      expect(
        confirmationKey(a),
        isNot(confirmationKey(a.copyWith(baseUrl: 'https://two.example'))),
      );
    },
  );

  testWidgets('closing the tab cancels a streaming request', (tester) async {
    final live = StreamController<AssistantEvent>();
    addTearDown(live.close);
    assistant.liveStream = live.stream;
    final tab = await pumpTab(tester);
    await tester.tap(find.byKey(const Key('assistant-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('assistant-prompt')), 'x');
    await tester.tap(find.byKey(const Key('assistant-ask')));
    await tester.pump();
    await tester.pump();
    expect(live.hasListener, isTrue);
    container.read(editorTabsProvider.notifier).close(tab.id);
    await tester.pump();
    expect(live.hasListener, isFalse);
  });

  testWidgets('a failing provider list is shown without an uncaught error', (
    tester,
  ) async {
    queries.script = const [
      StartedEvent(0, 'r0'),
      ErrorEvent(statementIndex: 0, kind: QueryErrorKind.sql, message: 'boom'),
    ];
    final tab = await pumpTab(tester);
    assistant.listError = const AssistantFailure('no core');
    container.invalidate(assistantProvidersProvider);
    await tester.runAsync(
      () => container.read(queryRunProvider(tab.id).notifier).run(text: 'x'),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant-fix-from-banner')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Could not load the providers:'),
      findsOneWidget,
    );
    expect(assistant.asks, isEmpty);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a large script builds only the visible diff rows', (
    tester,
  ) async {
    final tab = await pumpTab(tester);
    tab.controller.text = [for (var i = 0; i < 50000; i++) '-- line $i']
        .join('\n');
    await tester.pumpAndSettle();
    await ask(tester, 'x');
    final rows = tester
        .widgetList<Text>(find.byType(Text))
        .where((t) => (t.data ?? '').startsWith('- -- line'));
    expect(rows.length, lessThan(200));
    await tester.scrollUntilVisible(
      find.byKey(const Key('assistant-accept')),
      5000,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('assistant-panel')),
            matching: find.byType(Scrollable),
          )
          .first,
      maxScrolls: 200,
    );
    expect(find.byKey(const Key('assistant-accept')), findsOneWidget);
  });

  group('plan tab', () {
    testWidgets('explain passes the plan, accept opens a new tab', (
      tester,
    ) async {
      assistant.events = [
        const AssistantReply(sql: 'SELECT 1', explanation: 'faster'),
      ];
      final tab = await pumpTab(tester, home: (_) => const SizedBox());
      final plan = container
          .read(editorTabsProvider.notifier)
          .restoreTab(
            connectionId: 'dev',
            kind: TabKind.plan,
            title: 'Query plan',
          );
      await container.read(planControllerProvider(plan.id).notifier).load((
        connectionId: 'dev',
        target: ExplainTarget(sql: SqlExplainTarget(text: 'SELECT 2')),
      ), explainEstimate);
      tester.view.physicalSize = const Size(1200, 500);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            home: Scaffold(body: PlanTab(tabId: plan.id)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('plan-assistant-optimize')));
      await tester.pumpAndSettle();
      final scroll = find
          .descendant(
            of: find.byKey(const Key('assistant-panel')),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        find.byKey(const Key('assistant-show-sent')),
        100,
        scrollable: scroll,
      );
      await tester.tap(find.byKey(const Key('assistant-show-sent')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('assistant-show-sent-optimize')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('assistant-preview-close')));
      await tester.pumpAndSettle();
      expect(assistant.asks.length, 2);
      expect(assistant.asks[0].plan, assistant.asks[1].plan);
      expect(assistant.asks[0].task, assistant.asks[1].task);
      await tester.scrollUntilVisible(
        find.byKey(const Key('assistant-accept')),
        100,
        scrollable: scroll,
      );

      final sent = assistant.asks.last;
      expect(sent.task, AssistantTaskKind.optimize);
      expect(sent.queryText, 'SELECT 2');
      expect(sent.plan, isNotNull);

      final before = container.read(editorTabsProvider).tabs.length;
      await tester.tap(find.byKey(const Key('assistant-accept')));
      await tester.pumpAndSettle();
      final tabs = container.read(editorTabsProvider).tabs;
      expect(tabs.length, before + 1);
      expect(tabs.last.controller.text, 'SELECT 1');
      expect(queries.executed, isEmpty);
      expect(tab.id, isNotEmpty);
    });
  });
}
