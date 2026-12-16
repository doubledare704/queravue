import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connections_controller.dart';
import '../../connections/domain/models.dart';
import '../application/mcp_controllers.dart';
import '../domain/mcp_setup.dart';

class McpAccessTab extends ConsumerWidget {
  const McpAccessTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(connectionsControllerProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (list) => list.isEmpty
              ? const Center(child: Text('No connections.'))
              : ListView.builder(
                  itemCount: list.length,
                  itemBuilder: (context, i) => _Row(profile: list[i]),
                ),
        );
  }
}

class _Row extends ConsumerWidget {
  const _Row({required this.profile});

  final ConnectionProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reason = mcpAccessLockReason(profile);
    return ListTile(
      key: Key('mcp.access.${profile.id}'),
      title: Text(profile.name),
      subtitle: reason == null ? null : Text(reason),
      trailing: SegmentedButton<McpAccessLevel>(
        showSelectedIcon: false,
        segments: [
          for (final level in McpAccessLevel.values)
            ButtonSegment(value: level, label: Text(mcpAccessLabel(level))),
        ],
        selected: {reason == null ? profile.mcpAccess : McpAccessLevel.off},
        onSelectionChanged: reason == null
            ? (s) => setMcpAccess(ref, profile, s.first)
            : null,
      ),
    );
  }
}
