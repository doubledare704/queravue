import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/widgets/confirm_apply_dialog.dart';
import '../../connections/application/connections_controller.dart';
import '../application/change_controller.dart';
import '../domain/rbac_models.dart';

const _maxConfirmationRounds = 3;

/// Applies the previewed change, asking for the confirmations the preview
/// warns about and any the server still demands. True once it is applied.
Future<bool> applyChangeFlow(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
  RbacChange change,
) async {
  final notifier = ref.read(changeControllerProvider(connectionId).notifier);
  final preview = ref.read(changeControllerProvider(connectionId)).preview;
  if (preview == null) return false;
  var confirmed = false;
  var lockoutConfirmed = false;
  if (preview.has(RbacWarningKind.production)) {
    confirmed = await _confirmProduction(context, ref, connectionId, preview);
    if (!confirmed) return false;
  }
  if (preview.has(RbacWarningKind.selfLockout)) {
    if (!context.mounted) return false;
    lockoutConfirmed = await confirmSelfLockout(context);
    if (!lockoutConfirmed) return false;
  }
  for (var round = 0; round < _maxConfirmationRounds; round++) {
    final outcome = await notifier.apply(
      change,
      confirmed: confirmed,
      confirmedSelfLockout: lockoutConfirmed,
    );
    if (!context.mounted) return outcome is Applied;
    switch (outcome) {
      case Applied():
        return true;
      case NeedsConfirmation():
        confirmed = await _confirmProduction(
          context,
          ref,
          connectionId,
          ref.read(changeControllerProvider(connectionId)).preview,
        );
        if (!confirmed) return false;
      case NeedsSelfLockoutConfirmation():
        lockoutConfirmed = await confirmSelfLockout(context);
        if (!lockoutConfirmed) return false;
      case PreviewWentStale() || ApplyFailed():
        return false;
    }
  }
  return false;
}

Future<bool> _confirmProduction(
  BuildContext context,
  WidgetRef ref,
  String connectionId,
  RbacPreview? preview,
) async {
  final profiles = ref.read(connectionsControllerProvider).value ?? const [];
  final name =
      profiles.where((c) => c.id == connectionId).firstOrNull?.name ??
      connectionId;
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => ConfirmApplyDialog(
      targetName: name,
      production: true,
      summaryLine: 'Change users, roles or grants on $name.',
      destructiveLine: preview?.script.split('\n').first,
    ),
  );
  return result ?? false;
}

Future<bool> confirmSelfLockout(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      key: const Key('rbac-lockout-dialog'),
      title: const Text('You may lock yourself out'),
      content: const Text(
        'This change can remove the access of the login Queravue is '
        'connected as. You might not be able to undo it from this connection.',
      ),
      actions: [
        TextButton(
          key: const Key('rbac-lockout-cancel'),
          autofocus: true,
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('rbac-lockout-confirm'),
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Apply anyway'),
        ),
      ],
    ),
  );
  return result ?? false;
}
