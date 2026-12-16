import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../agent/application/agent_controller.dart';
import '../../agent/application/agent_log_reveal.dart';

enum _AgentMenuAction { restart, stop, showLog }

class AgentBanner extends ConsumerWidget {
  const AgentBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final agent = ref.watch(agentControllerProvider);
    final controller = ref.read(agentControllerProvider.notifier);
    final cs = Theme.of(context).colorScheme;
    final running = agent.enabled && agent.running;

    final (IconData icon, String text) = switch (agent.phase) {
      AgentPhase.enabling => (Icons.sync, 'Enabling the background agent…'),
      AgentPhase.draining => (Icons.sync, 'Stopping the agent…'),
      AgentPhase.restarting => (Icons.sync, 'Restarting the agent…'),
      AgentPhase.awaitingDisableDecision => (
        Icons.hourglass_bottom,
        'Jobs are still running (${agent.activeRuns}).',
      ),
      AgentPhase.idle when agent.binaryMissing => (
        Icons.error_outline,
        'Background agent binary is missing.',
      ),
      AgentPhase.idle when running => (
        Icons.check_circle_outline,
        'Background agent running'
            '${agent.version.isEmpty ? '' : ' · ${agent.version}'}'
            ' · jobs run when Queravue is closed',
      ),
      AgentPhase.idle when agent.enabled => (
        Icons.pause_circle_outline,
        'Background agent is installed but not running.',
      ),
      AgentPhase.idle => (
        Icons.power_settings_new,
        'Off · Jobs run only while Queravue is open',
      ),
    };

    final busy =
        agent.phase == AgentPhase.enabling ||
        agent.phase == AgentPhase.draining ||
        agent.phase == AgentPhase.restarting;

    return Container(
      key: const Key('agent-banner'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      color: running ? cs.secondaryContainer : cs.surfaceContainerHigh,
      child: Row(
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              agent.error == null ? text : '$text ${agent.error}',
              key: const Key('agent-banner-text'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (agent.phase == AgentPhase.awaitingDisableDecision) ...[
            TextButton(
              key: const Key('agent-stop-now'),
              onPressed: controller.disableNow,
              child: const Text('Stop now'),
            ),
            TextButton(
              key: const Key('agent-keep-running'),
              onPressed: controller.keepRunning,
              child: const Text('Keep running'),
            ),
          ] else if (!busy && !agent.enabled)
            TextButton(
              key: const Key('agent-enable'),
              onPressed: controller.enable,
              child: const Text('Enable'),
            )
          else if (!busy)
            PopupMenuButton<_AgentMenuAction>(
              key: const Key('agent-menu'),
              tooltip: 'Agent actions',
              iconSize: 18,
              onSelected: (action) => switch (action) {
                _AgentMenuAction.restart => controller.restart(),
                _AgentMenuAction.stop => controller.disable(),
                _AgentMenuAction.showLog => ref.read(agentLogRevealProvider)(),
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: _AgentMenuAction.restart,
                  child: Text('Restart agent'),
                ),
                PopupMenuItem(
                  value: _AgentMenuAction.stop,
                  child: Text('Stop agent'),
                ),
                PopupMenuItem(
                  value: _AgentMenuAction.showLog,
                  child: Text('Show agent log'),
                ),
              ],
            )
          else
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          if (!busy && !agent.enabled)
            IconButton(
              key: const Key('agent-show-log'),
              tooltip: 'Show agent log',
              iconSize: 16,
              visualDensity: VisualDensity.compact,
              onPressed: ref.read(agentLogRevealProvider),
              icon: const Icon(Icons.folder_open_outlined),
            ),
        ],
      ),
    );
  }
}
