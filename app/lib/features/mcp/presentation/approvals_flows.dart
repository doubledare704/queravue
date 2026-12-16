import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/approvals_controller.dart';
import 'approvals_dialog.dart';

Future<void> showApprovals(BuildContext context, WidgetRef ref) async {
  final state = ref.read(approvalsProvider);
  if (state.dialogOpen || state.queue.isEmpty) return;
  final controller = ref.read(approvalsProvider.notifier)..setDialogOpen(true);
  try {
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const ApprovalsDialog(),
    );
  } finally {
    controller.setDialogOpen(false);
  }
}

/// Keeps the approvals controller alive for the whole session and opens the
/// dialog when a request arrives.
class ApprovalsHost extends ConsumerWidget {
  const ApprovalsHost({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(approvalsProvider.select((s) => s.queue.length), (prev, next) {
      if (next > (prev ?? 0)) showApprovals(context, ref);
    });
    return child;
  }
}
