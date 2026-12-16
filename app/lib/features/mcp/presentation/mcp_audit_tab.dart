import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/mcp_controllers.dart';

class McpAuditTab extends ConsumerWidget {
  const McpAuditTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(mcpAuditProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (items) => items.isEmpty
              ? const Center(child: Text('No MCP calls yet.'))
              : ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final e = items[i];
                    return ListTile(
                      dense: true,
                      leading: Icon(
                        e.isSuccess
                            ? Icons.check_circle_outline
                            : Icons.error_outline,
                        color: e.isSuccess
                            ? null
                            : Theme.of(context).colorScheme.error,
                      ),
                      title: Text(
                        e.queryText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${e.clientName.isEmpty ? 'unknown client' : e.clientName}'
                        ' · ${e.startedAt.toLocal()}'
                        '${e.isSuccess ? '' : ' · ${e.error}'}',
                      ),
                    );
                  },
                ),
        );
  }
}
