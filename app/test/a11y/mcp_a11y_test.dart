import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/features/assistant/data/assistant_repository.dart';
import 'package:queravue/core_client/core_connection.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/assistant/presentation/assistant_settings_dialog.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/mcp/application/approvals_controller.dart';
import 'package:queravue/features/mcp/data/mcp_repository.dart';
import 'package:queravue/features/mcp/domain/mcp_approval.dart';
import 'package:queravue/features/mcp/presentation/approvals_dialog.dart';

import '../support/a11y.dart';
import '../support/fake_assistant.dart';
import '../support/fake_connections_repository.dart';
import '../support/fake_mcp.dart';
import '../support/providers.dart';

class _Status extends CoreStatusController {
  @override
  CoreStatus build() => const CoreConnected(
    CoreInfo(
      version: '0.1.0-dev',
      protocolVersion: 19,
      capabilities: {'mcp', 'assistant'},
    ),
  );
}

Future<void> _pumpSettings(
  WidgetTester tester,
  ThemeData theme,
  String tab,
) async {
  useWindow(tester);
  final mcp = FakeMcpRepository()
    ..auditPages.add(const McpAuditPage(entries: [], nextPageToken: ''));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...fakeCoreOverrides(FakeConnectionsRepository()),
        assistantRepositoryProvider.overrideWithValue(
          FakeAssistantRepository(),
        ),
        mcpRepositoryProvider.overrideWithValue(mcp),
        coreStatusProvider.overrideWith(_Status.new),
      ],
      child: MaterialApp(
        theme: theme,
        home: dialogLauncher((_) => const AssistantSettingsDialog()),
      ),
    ),
  );
  await openDialog(tester);
  await tester.tap(find.text(tab));
  await tester.pumpAndSettle();
}

void main() {
  for (final tab in ['Providers', 'MCP access', 'MCP setup', 'MCP audit']) {
    testScreenAccessibility(
      'settings: $tab',
      (tester, theme) => _pumpSettings(tester, theme, tab),
    );
  }

  testScreenAccessibility('MCP approvals', (tester, theme) async {
    useWindow(tester);
    final repo = FakeMcpRepository();
    final now = DateTime(2026, 1, 1, 12);
    final container = ProviderContainer(
      overrides: [
        ...fakeCoreOverrides(FakeConnectionsRepository()),
        mcpRepositoryProvider.overrideWithValue(repo),
        approvalsClockProvider.overrideWithValue(() => now),
        coreStatusProvider.overrideWith(_Status.new),
      ],
    );
    addTearDown(container.dispose);
    container.listen(approvalsProvider, (_, _) {});
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: theme,
          home: dialogLauncher((_) => const ApprovalsDialog()),
        ),
      ),
    );
    repo.watcher.add(
      ApprovalPending(
        approvalRequest('a1', expiresAt: now.add(const Duration(minutes: 2))),
      ),
    );
    await tester.pump();
    await openDialog(tester);
  });
}
