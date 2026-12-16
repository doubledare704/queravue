import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../mcp/presentation/mcp_access_tab.dart';
import '../../mcp/presentation/mcp_audit_tab.dart';
import '../../mcp/presentation/mcp_setup_tab.dart';
import 'providers_tab.dart';

Future<void> showAssistantSettings(BuildContext context, WidgetRef ref) =>
    showDialog<void>(
      context: context,
      builder: (_) => const AssistantSettingsDialog(),
    );

class AssistantSettingsDialog extends StatelessWidget {
  const AssistantSettingsDialog({super.key});

  static const _tabs = <(String, Widget)>[
    ('Providers', ProvidersTab()),
    ('MCP access', McpAccessTab()),
    ('MCP setup', McpSetupTab()),
    ('MCP audit', McpAuditTab()),
  ];

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: _tabs.length,
      child: Dialog(
        child: SizedBox(
          width: 760,
          height: 520,
          child: Column(
            children: [
              TabBar(tabs: [for (final t in _tabs) Tab(text: t.$1)]),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: TabBarView(children: [for (final t in _tabs) t.$2]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
