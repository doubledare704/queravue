import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connections_controller.dart';
import '../../connections/domain/models.dart';
import '../application/mcp_controllers.dart';

class McpAuditTab extends ConsumerWidget {
  const McpAuditTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(mcpAuditProvider);
    final connections = ref.watch(connectionsControllerProvider).value;
    final names = <String, String>{
      for (final c in connections ?? <ConnectionProfile>[]) c.id: c.name,
    };
    if (state.entries.isEmpty) {
      if (state.loading) {
        return const Center(child: CircularProgressIndicator());
      }
      if (state.error == null) {
        return const Center(child: Text('No MCP calls yet.'));
      }
      return _Failed(message: state.error!);
    }
    final error = Theme.of(context).colorScheme.error;
    return ListView.builder(
      itemCount: state.entries.length + 1,
      itemBuilder: (context, i) {
        if (i == state.entries.length) {
          return _Footer(state: state);
        }
        final e = state.entries[i];
        final connection = names[e.connectionId] ?? e.connectionId;
        return ListTile(
          dense: true,
          leading: Icon(
            e.isSuccess ? Icons.check_circle_outline : Icons.error_outline,
            color: e.isSuccess ? null : error,
          ),
          title: Text(
            [
              e.tool,
              if (connection.isNotEmpty) connection,
              if (e.classification.isNotEmpty) e.classification,
            ].join(' · '),
          ),
          subtitle: Text(
            '${e.clientName.isEmpty ? 'unknown client' : e.clientName}'
            ' · ${e.time.toLocal()}'
            ' · ${e.rows} rows'
            '${e.isSuccess ? '' : ' · ${e.errorKind}'}',
          ),
        );
      },
    );
  }
}

class _Footer extends ConsumerWidget {
  const _Footer({required this.state});

  final McpAuditState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (state.loading) {
      return const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (state.error != null) return _Failed(message: state.error!);
    if (!state.hasMore) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.all(8),
      child: Center(
        child: TextButton(
          onPressed: ref.read(mcpAuditProvider.notifier).loadMore,
          child: const Text('Load more'),
        ),
      ),
    );
  }
}

class _Failed extends ConsumerWidget {
  const _Failed({required this.message});

  final String message;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message),
        TextButton(
          onPressed: ref.read(mcpAuditProvider.notifier).reload,
          child: const Text('Reload'),
        ),
      ],
    ),
  );
}
