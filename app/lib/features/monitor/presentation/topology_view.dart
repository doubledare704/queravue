import 'package:material_ui/material_ui.dart';

import '../application/topology_controller.dart';
import '../domain/monitor_models.dart';
import 'monitor_error_banner.dart';

class TopologyView extends StatelessWidget {
  const TopologyView({
    super.key,
    required this.state,
    required this.onRefresh,
    required this.onAcknowledgePrimaryChange,
  });

  final TopologyState state;
  final VoidCallback onRefresh;
  final VoidCallback onAcknowledgePrimaryChange;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final topology = state.topology;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (topology != null)
                Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: const Icon(Icons.hub_outlined, size: 15),
                  label: Text(topologyKindLabel(topology.kind)),
                ),
              if (topology != null && topology.readPreference.isNotEmpty)
                Chip(
                  key: const Key('topology-read-preference'),
                  visualDensity: VisualDensity.compact,
                  label: Text('Read preference: ${topology.readPreference}'),
                ),
              if (topology != null)
                for (final stat in topology.details)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text('${stat.label}: ${stat.value}'),
                  ),
              Text(
                'Polls every 5s',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              if (state.loading)
                const SizedBox.square(
                  dimension: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              IconButton(
                key: const Key('topology-refresh'),
                tooltip: 'Refresh topology',
                icon: const Icon(Icons.refresh, size: 18),
                onPressed: onRefresh,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        if (state.changedPrimaryMemberIds.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Container(
              key: const Key('topology-primary-changed-banner'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: cs.primary.withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.swap_horiz,
                    size: 18,
                    color: cs.onPrimaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Primary changed since the previous poll.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: cs.onPrimaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: onAcknowledgePrimaryChange,
                    child: const Text('Dismiss'),
                  ),
                ],
              ),
            ),
          ),
        if (state.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: MonitorErrorBanner(
              key: const Key('topology-error'),
              error: state.error!,
              actionLabel: 'Retry',
              onAction: onRefresh,
            ),
          ),
        Expanded(
          child: topology == null
              ? Center(
                  child: state.loading && state.error == null
                      ? const CircularProgressIndicator()
                      : Text(
                          'No topology reported yet.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                )
              : topology.groups.isEmpty
              ? Center(
                  child: Text(
                    'No topology groups reported.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.builder(
                  key: const Key('topology-groups-list'),
                  padding: const EdgeInsets.all(12),
                  itemCount: topology.groups.length,
                  itemBuilder: (context, index) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _TopologyGroupCard(
                      group: topology.groups[index],
                      currentMemberId: topology.currentMemberId,
                      changedPrimaryMemberIds: state.changedPrimaryMemberIds,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _TopologyGroupCard extends StatelessWidget {
  const _TopologyGroupCard({
    required this.group,
    required this.currentMemberId,
    required this.changedPrimaryMemberIds,
  });

  final TopologyGroup group;
  final String currentMemberId;
  final Set<String> changedPrimaryMemberIds;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final kindLabel = topologyGroupKindLabel(group.kind);
    final icon = switch (group.kind) {
      TopologyGroupKind.replicaSet => Icons.storage_outlined,
      TopologyGroupKind.shard => Icons.dns_outlined,
      TopologyGroupKind.config => Icons.settings_outlined,
      TopologyGroupKind.routers => Icons.alt_route,
      TopologyGroupKind.sentinels => Icons.visibility_outlined,
      TopologyGroupKind.unspecified => Icons.group_work_outlined,
    };

    return Card(
      key: Key('topology-group-${group.key}'),
      margin: EdgeInsets.zero,
      elevation: 0,
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(icon, size: 16, color: cs.primary),
                Text(
                  group.name.isEmpty ? kindLabel : '$kindLabel · ${group.name}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${group.members.length} members',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
                for (final stat in group.details)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      '${stat.label}: ${stat.value}',
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            for (var i = 0; i < group.members.length; i++) ...[
              if (i > 0) const SizedBox(height: 6),
              _TopologyMemberTile(
                member: group.members[i],
                isCurrent:
                    group.members[i].isCurrent ||
                    (currentMemberId.isNotEmpty &&
                        group.members[i].id == currentMemberId),
                primaryChanged: changedPrimaryMemberIds.contains(
                  group.members[i].id,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TopologyMemberTile extends StatelessWidget {
  const _TopologyMemberTile({
    required this.member,
    required this.isCurrent,
    required this.primaryChanged,
  });

  final TopologyMember member;
  final bool isCurrent;
  final bool primaryChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final roleColor = switch (member.role) {
      TopologyRole.primary => cs.primaryContainer,
      TopologyRole.arbiter ||
      TopologyRole.hidden ||
      TopologyRole.delayed => cs.surfaceContainerHighest,
      _ => cs.secondaryContainer,
    };

    return Container(
      key: Key('topology-member-${member.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: primaryChanged
            ? cs.primaryContainer.withValues(alpha: 0.35)
            : cs.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: primaryChanged
              ? cs.primary
              : isCurrent
              ? cs.secondary
              : cs.outlineVariant.withValues(alpha: 0.6),
          width: primaryChanged || isCurrent ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                member.healthy ? Icons.check_circle : Icons.error,
                size: 14,
                color: member.healthy ? Colors.green : cs.error,
              ),
              Text(
                member.address,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                ),
              ),
              _Badge(
                label: topologyRoleLabel(member.role),
                background: roleColor,
              ),
              if (member.state.isNotEmpty)
                _Badge(
                  label: member.state,
                  background: cs.surfaceContainerHighest,
                ),
              if (isCurrent)
                _Badge(
                  key: Key('topology-current-${member.id}'),
                  label: 'Current',
                  background: cs.tertiaryContainer,
                  foreground: cs.onTertiaryContainer,
                ),
              if (primaryChanged)
                _Badge(
                  key: Key('topology-primary-changed-${member.id}'),
                  label: 'New primary',
                  background: cs.primary,
                  foreground: cs.onPrimary,
                ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                'Lag: ${formatLagSeconds(member.lagSeconds)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (member.syncSource.isNotEmpty)
                Text(
                  'Sync: ${member.syncSource}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              if (member.priority != null)
                Text(
                  'Priority: ${member.priority}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              if (member.votes != null)
                Text(
                  'Votes: ${member.votes}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              if (member.version.isNotEmpty)
                Text(
                  'v${member.version}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              if (member.uptimeSeconds != null)
                Text(
                  'Uptime: ${formatUptimeSeconds(member.uptimeSeconds)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              for (final stat in member.details)
                Text(
                  '${stat.label}: ${stat.value}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({
    super.key,
    required this.label,
    required this.background,
    this.foreground,
  });

  final String label;
  final Color background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: foreground, fontWeight: FontWeight.w600),
      ),
    );
  }
}
