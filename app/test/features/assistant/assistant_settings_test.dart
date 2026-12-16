import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/assistant/data/assistant_repository.dart';
import 'package:queravue/features/assistant/domain/assistant_models.dart';
import 'package:queravue/features/assistant/presentation/assistant_settings_dialog.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/mcp/data/mcp_repository.dart';
import 'package:queravue/features/mcp/domain/mcp_approval.dart';

import '../../support/fake_assistant.dart';
import '../../support/fake_connections_repository.dart';
import '../../support/fake_mcp.dart';
import '../../support/providers.dart';

void main() {
  late FakeAssistantRepository assistant;
  late FakeConnectionsRepository connections;

  setUp(() {
    assistant = FakeAssistantRepository();
    connections = FakeConnectionsRepository(
      initial: const [
        ConnectionProfile(id: 'dev', name: 'dev', engineId: 'postgres'),
        ConnectionProfile(
          id: 'prod',
          name: 'prod',
          engineId: 'postgres',
          production: true,
        ),
      ],
    );
  });

  Future<void> pump(WidgetTester tester, {FakeMcpRepository? mcp}) async {
    tester.view.physicalSize = const Size(1400, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...fakeCoreOverrides(connections),
          assistantRepositoryProvider.overrideWithValue(assistant),
          mcpRepositoryProvider.overrideWithValue(mcp ?? FakeMcpRepository()),
        ],
        child: const MaterialApp(
          home: Scaffold(body: AssistantSettingsDialog()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openTab(WidgetTester tester, String name) async {
    await tester.tap(find.text(name));
    await tester.pumpAndSettle();
  }

  testWidgets('adds a provider, sends the key to core, tests, picks a model', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('No providers yet.'), findsOneWidget);

    await tester.tap(find.text('Add provider'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('assistant.name')), 'Work');
    await tester.enterText(find.byKey(const Key('assistant.apiKey')), 'sk-1');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(assistant.savedKeys['p1'], 'sk-1');
    expect(find.text('A key is stored. Type to replace it.'), findsOneWidget);

    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();
    expect(find.text('Connected in 42 ms'), findsOneWidget);

    await tester.tap(find.text('Load models'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('assistant.modelPick')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Big one').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(assistant.providers.single.model, 'm-big');
  });

  testWidgets('shows a failed test in place', (tester) async {
    assistant.providers.add(
      const AssistantProviderConfig(
        id: 'p9',
        name: 'Bad',
        kind: ProviderKind.anthropic,
      ),
    );
    assistant.testFailure = const AssistantFailure('Key rejected');
    await pump(tester);
    await tester.tap(find.text('Bad'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Test'));
    await tester.pumpAndSettle();
    expect(find.text('Key rejected'), findsOneWidget);
  });

  testWidgets('MCP access is editable off production and locked on it', (
    tester,
  ) async {
    await pump(tester);
    await openTab(tester, 'MCP access');

    final prodRow = find.byKey(const Key('mcp.access.prod'));
    expect(
      find.descendant(
        of: prodRow,
        matching: find.text(
          'Production connections are never served over MCP.',
        ),
      ),
      findsOneWidget,
    );
    final prodButton = tester.widget<SegmentedButton<McpAccessLevel>>(
      find.descendant(
        of: prodRow,
        matching: find.byType(SegmentedButton<McpAccessLevel>),
      ),
    );
    expect(prodButton.onSelectionChanged, isNull);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('mcp.access.dev')),
        matching: find.text('Read + write'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      connections.items.firstWhere((c) => c.id == 'dev').mcpAccess,
      McpAccessLevel.readWrite,
    );
  });

  testWidgets('setup tab shows both client snippets', (tester) async {
    await pump(tester);
    await openTab(tester, 'MCP setup');
    expect(
      find.text('claude mcp add queravue -- queravued mcp'),
      findsOneWidget,
    );
    expect(find.textContaining('"command": "queravued"'), findsOneWidget);
  });

  testWidgets('audit lists entries from ListAudit and pages with the token', (
    tester,
  ) async {
    McpAuditEntry entry(String tool, {String? error}) => McpAuditEntry(
      time: DateTime(2026, 1, 1),
      clientName: 'claude-code',
      tool: tool,
      connectionId: 'dev',
      classification: 'read',
      errorKind: error,
      rows: 3,
      duration: Duration.zero,
      fingerprint: 'f',
    );
    final mcp = FakeMcpRepository()
      ..auditPages.addAll([
        McpAuditPage(entries: [entry('run_query')], nextPageToken: 't2'),
        McpAuditPage(
          entries: [entry('execute', error: 'DENIED')],
          nextPageToken: '',
        ),
      ]);
    await pump(tester, mcp: mcp);
    await openTab(tester, 'MCP audit');
    expect(find.text('run_query · dev · read'), findsOneWidget);
    expect(find.textContaining('claude-code'), findsOneWidget);

    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(mcp.auditTokens, ['', 't2']);
    expect(find.text('execute · dev · read'), findsOneWidget);
    expect(find.textContaining('DENIED'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
  });

  testWidgets('audit failure offers a reload from the first page', (
    tester,
  ) async {
    final mcp = FakeMcpRepository()
      ..auditError = StateError('stale token')
      ..auditPages.add(
        McpAuditPage(
          entries: [
            McpAuditEntry(
              time: DateTime(2026, 1, 1),
              clientName: 'cursor',
              tool: 'run_query',
              connectionId: 'dev',
              classification: 'read',
              errorKind: null,
              rows: 1,
              duration: Duration.zero,
              fingerprint: 'f',
            ),
          ],
          nextPageToken: '',
        ),
      );
    await pump(tester, mcp: mcp);
    await openTab(tester, 'MCP audit');
    expect(find.textContaining('stale token'), findsOneWidget);
    await tester.tap(find.text('Reload'));
    await tester.pumpAndSettle();
    expect(find.text('run_query · dev · read'), findsOneWidget);
    expect(mcp.auditTokens, ['', '']);
  });
}
