import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/domain/workspace_models.dart';
import '../application/plan_controller.dart';
import '../data/plan_files.dart';
import '../domain/plan_compare.dart';
import '../domain/plan_file.dart';
import 'plan_compare_view.dart';
import 'plan_file_flows.dart';

void _say(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(SnackBar(content: Text(message)));
}

Future<PlanFile?> _readOrSay(
  BuildContext context,
  WidgetRef ref,
  FilePath file,
) async {
  try {
    return await ref.read(planFilesProvider).read(file);
  } catch (e) {
    if (context.mounted) _say(context, '$e');
    return null;
  }
}

Future<void> comparePlansFlow(BuildContext context, WidgetRef ref) async {
  final first = await pickPlanFile(
    context,
    ref,
    title: 'Compare plans: first plan',
    confirm: 'Next',
  );
  if (first == null || !context.mounted) return;
  final before = await _readOrSay(context, ref, first);
  if (before == null || !context.mounted) return;
  await _pickSecondAndShow(context, ref, first.path, before);
}

Future<void> comparePlanWithAnotherFlow(
  BuildContext context,
  WidgetRef ref,
  String tabId,
) async {
  final snapshot = ref.read(planControllerProvider(tabId).notifier).snapshot;
  if (snapshot == null) return;
  final shown =
      ref.read(planControllerProvider(tabId)).file ??
      await savePlanFlow(context, ref, tabId);
  if (shown == null || !context.mounted) return;
  await _pickSecondAndShow(context, ref, shown.path, snapshot);
}

Future<void> _pickSecondAndShow(
  BuildContext context,
  WidgetRef ref,
  String beforeName,
  PlanFile before,
) async {
  final second = await pickPlanFile(
    context,
    ref,
    title: 'Compare with plan',
    confirm: 'Compare',
  );
  if (second == null || !context.mounted) return;
  final after = await _readOrSay(context, ref, second);
  if (after == null || !context.mounted) return;
  final List<ComparedNode> rows;
  try {
    rows = comparePlans(before, after);
  } on PlanCompareRefusal catch (e) {
    _say(context, e.message);
    return;
  }
  await showDialog<void>(
    context: context,
    builder: (_) => Dialog.fullscreen(
      key: const Key('plan-compare-dialog'),
      child: PlanCompareView(
        beforeName: beforeName,
        afterName: second.path,
        rows: rows,
      ),
    ),
  );
}
