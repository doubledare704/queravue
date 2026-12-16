import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../domain/mcp_setup.dart';

class McpSetupTab extends StatelessWidget {
  const McpSetupTab({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: [
        const Text(
          'Clients start queravued as a stdio server. It starts the agent '
          'if none is running. Only connections set to Read or Read + write '
          'are visible to clients.',
        ),
        for (final client in McpClientKind.values) ...[
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${client.label} · ${client.where}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              IconButton(
                tooltip: 'Copy ${client.label} setup',
                icon: const Icon(Icons.copy),
                onPressed: () => Clipboard.setData(
                  ClipboardData(text: mcpSetupSnippet(client)),
                ),
              ),
            ],
          ),
          SelectableText(
            mcpSetupSnippet(client),
            key: Key('mcp.snippet.${client.name}'),
            style: const TextStyle(fontFamily: 'monospace'),
          ),
        ],
      ],
    );
  }
}
