import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../keybindings/application/keybindings_controller.dart';
import '../application/approvals_actions.dart';
import '../application/approvals_controller.dart';
import '../domain/mcp_approval.dart';

String formatCountdown(Duration d) {
  final s = d.inSeconds;
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

void _closeOwnRoute(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null || !route.isActive) return;
  if (route.isCurrent) {
    Navigator.of(context).pop();
  } else {
    Navigator.of(context).removeRoute(route);
  }
}

class ApprovalsDialog extends ConsumerWidget {
  const ApprovalsDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(approvalsProvider.select((s) => s.queue.isEmpty), (_, empty) {
      if (empty) _closeOwnRoute(context);
    });
    final state = ref.watch(approvalsProvider);
    final item = state.head;
    if (item == null) return const SizedBox.shrink();
    final controller = ref.read(approvalsProvider.notifier);
    final id = item.request.id;
    void deny() => item.ended
        ? controller.dismiss(id)
        : controller.decide(id, approve: false);
    final registry = ref.watch(actionRegistryProvider);
    final bindings = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.escape): deny,
      for (final e in registry.bindings.entries)
        if (!item.ended && e.value.id == approveActionId)
          e.key.activator: () => controller.decide(id, approve: true)
        else if (e.value.id == denyActionId)
          e.key.activator: deny,
    };
    return CallbackShortcuts(
      bindings: bindings,
      child: Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              key: ValueKey(id),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _Header(item: item, total: state.queue.length),
                  const SizedBox(height: 12),
                  _Details(request: item.request),
                  const SizedBox(height: 12),
                  _StatementBox(statement: item.request.statement),
                  if (state.error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      state.error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  _Actions(item: item, onDeny: deny),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({required this.item, required this.total});

  final ApprovalItem item;
  final int total;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now =
        ref.watch(approvalsNowProvider).value ??
        ref.watch(approvalsClockProvider)();
    final remaining = item.request.remaining(now);
    final String status;
    var warn = false;
    if (item.ended) {
      status = item.endedMessage;
    } else if (remaining == Duration.zero) {
      status = 'Timed out';
      warn = true;
    } else {
      status = 'Expires in ${formatCountdown(remaining)}';
      warn = remaining < const Duration(seconds: 15);
    }
    return Row(
      children: [
        Expanded(
          child: Text('MCP write approval', style: theme.textTheme.titleMedium),
        ),
        if (total > 1)
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Text(
              '$total in queue',
              key: const Key('approvals.count'),
              style: theme.textTheme.bodySmall,
            ),
          ),
        Text(
          status,
          key: const Key('approvals.status'),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: warn || item.ended ? theme.colorScheme.error : null,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.request});

  final McpApprovalRequest request;

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.bodySmall;
    Widget row(String name, Widget value) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 96, child: Text(name, style: label)),
          Expanded(child: value),
        ],
      ),
    );
    return Column(
      children: [
        row(
          'Client',
          Text(
            request.clientName.isEmpty ? 'unknown client' : request.clientName,
          ),
        ),
        row('Connection', Text(request.connectionName)),
        row(
          'Classification',
          Align(
            alignment: Alignment.centerLeft,
            child: Chip(
              label: Text(request.classification),
              visualDensity: VisualDensity.compact,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatementBox extends StatefulWidget {
  const _StatementBox({required this.statement});

  final String statement;

  @override
  State<_StatementBox> createState() => _StatementBoxState();
}

class _StatementBoxState extends State<_StatementBox> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: const Key('approvals.statement'),
      constraints: const BoxConstraints(maxHeight: 220),
      width: double.infinity,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Scrollbar(
        controller: _scroll,
        child: SingleChildScrollView(
          controller: _scroll,
          padding: const EdgeInsets.all(10),
          child: SelectableText(
            widget.statement,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontFamily: 'monospace',
            ),
          ),
        ),
      ),
    );
  }
}

class _Actions extends ConsumerWidget {
  const _Actions({required this.item, required this.onDeny});

  final ApprovalItem item;
  final VoidCallback onDeny;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(approvalsProvider.notifier);
    final now =
        ref.watch(approvalsNowProvider).value ??
        ref.watch(approvalsClockProvider)();
    final expired = item.request.remaining(now) == Duration.zero;
    final busy = ref.watch(approvalsProvider.select((s) => s.headSubmitting));
    return OverflowBar(
      alignment: MainAxisAlignment.spaceBetween,
      overflowAlignment: OverflowBarAlignment.end,
      spacing: 8,
      overflowSpacing: 8,
      children: [
        TextButton(
          key: const Key('approvals.later'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Decide later'),
        ),
        if (item.ended)
          FilledButton(
            key: const Key('approvals.dismiss'),
            autofocus: true,
            onPressed: onDeny,
            child: const Text('Dismiss'),
          )
        else
          OverflowBar(
            spacing: 8,
            overflowSpacing: 8,
            children: [
              FilledButton(
                key: const Key('approvals.deny'),
                autofocus: true,
                onPressed: busy ? null : onDeny,
                child: const Text('Deny'),
              ),
              OutlinedButton(
                key: const Key('approvals.approve'),
                onPressed: expired || busy
                    ? null
                    : () => controller.decide(item.request.id, approve: true),
                child: const Text('Approve'),
              ),
            ],
          ),
      ],
    );
  }
}
