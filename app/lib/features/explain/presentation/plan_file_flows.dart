import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/application/tab_files.dart';
import '../../workspace/application/workspace_controller.dart';
import '../../workspace/domain/workspace_models.dart';
import '../../workspace/presentation/workspace_dialogs.dart';
import '../application/plan_controller.dart';
import '../application/plan_file_opener.dart';
import '../data/plan_files.dart';
import '../domain/plan_file.dart';

void _say(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(SnackBar(content: Text(message)));
}

Future<FilePath?> savePlanFlow(
  BuildContext context,
  WidgetRef ref,
  String tabId,
) async {
  final controller = ref.read(planControllerProvider(tabId).notifier);
  final snapshot = controller.snapshot;
  if (snapshot == null) {
    _say(context, 'There is no plan to save yet.');
    return null;
  }
  final files = ref.read(planFilesProvider);
  final shownFile = ref.read(planControllerProvider(tabId)).file;
  final suggested =
      shownFile ?? await files.suggestedPath(_suggestedName(snapshot));
  if (!context.mounted) return null;
  if (suggested == null) {
    _say(context, 'No workspace folder is available.');
    return null;
  }
  final typed = await promptText(
    context,
    title: 'Save plan',
    label: 'File path in the workspace',
    initial: suggested.path,
    confirm: 'Save',
  );
  if (typed == null || !context.mounted) return null;
  final path = typed.trim().replaceAll(RegExp(r'^/+'), '');
  var outcome = await files.save(FilePath(suggested.root, path), snapshot);
  if (outcome is PlanFileExists && context.mounted) {
    if (!await _confirmReplace(context, outcome.file.name)) return null;
    outcome = await files.save(outcome.file, snapshot, overwrite: true);
  }
  if (!context.mounted) return null;
  switch (outcome) {
    case PlanSaved(:final file):
      _say(context, 'Saved plan to ${file.path}.');
      unawaited(
        ref
            .read(workspaceProvider.notifier)
            .reveal(FilePath(file.root, file.parent)),
      );
      return file;
    case PlanSaveFailed(:final message):
      _say(context, 'Save failed: $message');
    case PlanFileExists():
      break;
  }
  return null;
}

String _suggestedName(PlanFile plan) {
  final target = plan.target;
  final words = target.hasMongo()
      ? '${target.mongo.collection} ${target.mongo.command}'
      : target.sql.text.split(RegExp(r'\s+')).take(4).join(' ');
  final slug = words
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.isEmpty ? 'query' : slug;
}

Future<bool> _confirmReplace(BuildContext context, String name) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('plan-replace-dialog'),
        title: const Text('Replace plan file?'),
        content: Text('"$name" already exists in the workspace.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('plan-replace-confirm'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Replace'),
          ),
        ],
      ),
    ) ??
    false;

const _otherPath = FilePath('', '');

Future<FilePath?> pickPlanFile(
  BuildContext context,
  WidgetRef ref, {
  String title = 'Open plan',
  String confirm = 'Open',
}) async {
  final files = ref.read(planFilesProvider);
  final List<FilePath> saved;
  try {
    saved = await files.listSaved();
  } catch (e) {
    if (context.mounted) _say(context, '$e');
    return null;
  }
  if (!context.mounted) return null;
  final picked = await showDialog<FilePath>(
    context: context,
    builder: (context) => SimpleDialog(
      key: const Key('open-plan-dialog'),
      title: Text(title),
      children: [
        for (final file in saved)
          SimpleDialogOption(
            key: Key('saved-plan-${file.path}'),
            onPressed: () => Navigator.pop(context, file),
            child: Text(file.path),
          ),
        SimpleDialogOption(
          key: const Key('open-plan-path'),
          onPressed: () => Navigator.pop(context, _otherPath),
          child: const Text('Enter a workspace path…'),
        ),
      ],
    ),
  );
  if (picked == null || !context.mounted) return null;
  if (picked != _otherPath) return picked;
  final root = (await files.suggestedPath('query'))?.root;
  if (!context.mounted) return null;
  if (root == null) {
    _say(context, 'No workspace folder is available.');
    return null;
  }
  final typed = await promptText(
    context,
    title: title,
    label: 'File path in the workspace',
    initial: '$plansDir/',
    confirm: confirm,
  );
  if (typed == null) return null;
  return FilePath(
    root,
    withPlanFileExtension(typed.trim().replaceAll(RegExp(r'^/+'), '')),
  );
}

Future<void> openPlanFlow(BuildContext context, WidgetRef ref) async {
  final picked = await pickPlanFile(context, ref);
  if (picked == null || !context.mounted) return;
  final outcome = await openPlanFile(ref.read, picked);
  if (outcome is OpenFailed && context.mounted) _say(context, outcome.message);
}
