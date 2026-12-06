import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connections_controller.dart';
import '../application/compare_controller.dart';

Future<void> applyMigrationFlow(
  BuildContext context,
  WidgetRef ref,
  String tabId,
) async {
  final state = ref.read(compareControllerProvider(tabId));
  final preview = state.preview;
  final target = state.target;
  if (preview == null || target == null) return;
  final profiles = ref.read(connectionsControllerProvider).value ?? const [];
  final profile = profiles
      .where((c) => c.id == target.connectionId)
      .firstOrNull;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => ApplyMigrationDialog(
      targetName: profile?.name ?? target.connectionId,
      production: profile?.production ?? false,
      statements: preview.statements.length,
      destructive: preview.destructiveCount,
      transactional: preview.transactional,
    ),
  );
  if (confirmed ?? false) {
    await ref
        .read(compareControllerProvider(tabId).notifier)
        .apply(confirmed: true);
  }
}

/// Production targets need the connection name typed back.
class ApplyMigrationDialog extends StatefulWidget {
  const ApplyMigrationDialog({
    super.key,
    required this.targetName,
    required this.production,
    required this.statements,
    required this.destructive,
    required this.transactional,
  });

  final String targetName;
  final bool production;
  final int statements;
  final int destructive;
  final bool transactional;

  @override
  State<ApplyMigrationDialog> createState() => _ApplyMigrationDialogState();
}

class _ApplyMigrationDialogState extends State<ApplyMigrationDialog> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  bool get _ready =>
      !widget.production || _typed.text.trim() == widget.targetName;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return AlertDialog(
      key: const Key('apply-dialog'),
      title: Text('Apply to ${widget.targetName}'),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.statements} statement${widget.statements == 1 ? '' : 's'} '
              'will run on the target. '
              '${widget.transactional ? 'They run in one transaction.' : 'They are not transactional: a failure can leave a partial run.'}',
            ),
            if (widget.destructive > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  '${widget.destructive} destructive statement'
                  '${widget.destructive == 1 ? '' : 's'} can lose data.',
                  key: const Key('apply-destructive'),
                  style: TextStyle(color: cs.error),
                ),
              ),
            if (widget.production) ...[
              const SizedBox(height: 12),
              Text(
                'This is a production connection. Type its name to continue.',
                key: const Key('apply-production'),
                style: TextStyle(color: cs.error),
              ),
              TextField(
                key: const Key('apply-type-name'),
                controller: _typed,
                autofocus: true,
                onChanged: (_) => setState(() {}),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('apply-cancel'),
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('apply-confirm'),
          onPressed: _ready ? () => Navigator.pop(context, true) : null,
          child: Text('Apply to ${widget.targetName}'),
        ),
      ],
    );
  }
}
