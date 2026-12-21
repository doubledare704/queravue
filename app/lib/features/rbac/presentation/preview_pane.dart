import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../application/change_controller.dart';
import '../domain/rbac_models.dart';
import 'rbac_failure_banner.dart';

class PreviewPane extends ConsumerWidget {
  const PreviewPane({super.key, required this.connectionId});

  final String connectionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(changeControllerProvider(connectionId));
    final cs = Theme.of(context).colorScheme;
    final preview = state.preview;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (state.failure case final failure?) ...[
          RbacFailureBanner(failure),
          const SizedBox(height: 8),
        ],
        if (state.staleNotice) ...[
          Text(
            key: const Key('rbac-stale'),
            'The server changed since the preview. Review the new script '
            'before applying.',
            style: TextStyle(color: cs.error),
          ),
          const SizedBox(height: 8),
        ],
        if (state.busy) const LinearProgressIndicator(),
        if (preview == null && !state.busy && state.failure == null)
          Text(
            'Preview shows the script before anything runs.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (preview != null) ...[
          for (final w in preview.warnings) _WarningRow(w),
          Row(
            children: [
              Text('Script', style: Theme.of(context).textTheme.labelLarge),
              const Spacer(),
              IconButton(
                key: const Key('rbac-copy-script'),
                tooltip: 'Copy script',
                icon: const Icon(Icons.copy, size: 16),
                onPressed: () =>
                    Clipboard.setData(ClipboardData(text: preview.script)),
              ),
            ],
          ),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(maxHeight: 180),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(6),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                preview.script,
                key: const Key('rbac-script'),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _WarningRow extends StatelessWidget {
  const _WarningRow(this.warning);

  final RbacWarning warning;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (icon, label) = switch (warning.kind) {
      RbacWarningKind.production => (Icons.public, 'Production'),
      RbacWarningKind.selfLockout => (Icons.lock_person, 'Self-lockout'),
      RbacWarningKind.builtIn => (Icons.lock_outline, 'Built-in'),
      RbacWarningKind.other => (Icons.warning_amber, 'Warning'),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        label: '$label warning: ${warning.message}',
        excludeSemantics: true,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: cs.error),
            const SizedBox(width: 6),
            Expanded(child: Text(warning.message)),
          ],
        ),
      ),
    );
  }
}
