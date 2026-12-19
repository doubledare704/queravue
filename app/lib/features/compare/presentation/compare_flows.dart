import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/confirm_apply_dialog.dart';
import '../../connections/application/connections_controller.dart';
import '../../tasks/application/schedule_prefill.dart';
import '../../tasks/presentation/schedule_flows.dart';
import '../application/compare_capabilities.dart';
import '../application/compare_controller.dart';
import '../application/data_compare_controller.dart';
import '../domain/data_compare_models.dart';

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

Future<void> applySyncFlow(
  BuildContext context,
  WidgetRef ref,
  String tabId,
) async {
  final state = ref.read(dataCompareControllerProvider(tabId));
  if (!state.canApply) return;
  final writeSide = state.direction == SyncDirection.sourceToTarget
      ? state.target
      : state.source;
  if (writeSide == null) return;
  final profiles = ref.read(connectionsControllerProvider).value ?? const [];
  final profile = profiles
      .where((c) => c.id == writeSide.connectionId)
      .firstOrNull;
  final production = profile?.production ?? false;
  final targetName = profile?.name ?? writeSide.connectionId;

  if (!production && !state.includeDeletes) {
    await ref
        .read(dataCompareControllerProvider(tabId).notifier)
        .applySync(dryRun: false, confirmed: true);
    return;
  }

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => ConfirmApplyDialog(
      targetName: targetName,
      production: production,
      summaryLine:
          'Sync changes will be applied to $targetName in batched transactions.',
      destructiveLine: state.includeDeletes
          ? 'Deletes are enabled: target-only rows in the selection will be deleted.'
          : null,
    ),
  );
  if (confirmed ?? false) {
    await ref
        .read(dataCompareControllerProvider(tabId).notifier)
        .applySync(dryRun: false, confirmed: true);
  }
}

/// Production targets need the connection name typed back.
class ApplyMigrationDialog extends StatelessWidget {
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
  Widget build(BuildContext context) => ConfirmApplyDialog(
    targetName: targetName,
    production: production,
    summaryLine:
        '$statements statement${statements == 1 ? '' : 's'} will run on the target. '
        '${transactional ? 'They run in one transaction.' : 'They are not transactional: a failure can leave a partial run.'}',
    destructiveLine: destructive > 0
        ? '$destructive destructive statement${destructive == 1 ? '' : 's'} can lose data.'
        : null,
  );
}

Future<void> scheduleCompareFlow(
  BuildContext context,
  WidgetRef ref,
  String tabId,
) async {
  final state = ref.read(compareControllerProvider(tabId));
  final source = state.source;
  final target = state.target;
  if (source == null || target == null) return;
  final pairs = ref.read(dataCompareControllerProvider(tabId)).pairs;
  final names = {
    for (final c in ref.read(connectionsControllerProvider).value ?? const [])
      c.id: c.name,
  };
  await scheduleDraftFlow(
    context,
    compareDraftFromSides(
      name:
          'Compare ${names[source.connectionId] ?? source.connectionId}'
          ' → ${names[target.connectionId] ?? target.connectionId}',
      source: source,
      target: target,
      schema: ref.read(compareSchemaAvailableProvider),
      data: ref.read(compareDataAvailableProvider) && pairs.isNotEmpty,
      pairs: pairs,
    ),
  );
}
