import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../schema/application/schema_controller.dart';
import '../../schema/domain/schema_models.dart';
import '../../workspace/domain/workspace_models.dart';
import '../../workspace/presentation/workspace_dialogs.dart' show promptText;
import '../application/mock_data_controller.dart';
import '../data/mock_spec_files.dart';
import 'run_panel.dart';

void _say(BuildContext context, String message) {
  ScaffoldMessenger.maybeOf(context)
      ?.showSnackBar(SnackBar(content: Text(message)));
}

/// Tables or collections the schema tree has loaded so far.
List<TableRef> loadedMockCandidates(WidgetRef ref, String connectionId) {
  final tree = ref.read(schemaTreeProvider(connectionId));
  return [
    for (final nodes in tree.childrenByKey.values)
      for (final node in nodes)
        if (node is ObjectNode &&
            (tree.documentStore ? node.type.isCollection : node.type.isTable))
          node.tableRef,
  ];
}

Future<List<TableRef>?> pickMockTargets(
  BuildContext context,
  WidgetRef ref,
  String connectionId, {
  Set<TableRef> already = const {},
}) {
  final candidates = [
    for (final c in loadedMockCandidates(ref, connectionId))
      if (!already.contains(c)) c,
  ];
  return showDialog<List<TableRef>>(
    context: context,
    builder: (_) => MockTargetPicker(candidates: candidates),
  );
}

class MockTargetPicker extends StatefulWidget {
  const MockTargetPicker({super.key, required this.candidates});

  final List<TableRef> candidates;

  @override
  State<MockTargetPicker> createState() => _MockTargetPickerState();
}

class _MockTargetPickerState extends State<MockTargetPicker> {
  final _chosen = <TableRef>{};
  String _filter = '';

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final c in widget.candidates)
        if (c.qualifiedName.toLowerCase().contains(_filter)) c,
    ];
    return AlertDialog(
      title: const Text('Choose what to generate'),
      content: SizedBox(
        width: 420,
        height: 380,
        child: widget.candidates.isEmpty
            ? const Center(
                child: Text(
                  'Nothing loaded yet. Expand a schema in the tree first.',
                  textAlign: TextAlign.center,
                ),
              )
            : Column(
                children: [
                  TextField(
                    key: const Key('mock-pick-filter'),
                    decoration: const InputDecoration(
                      hintText: 'Filter…',
                      prefixIcon: Icon(Icons.search, size: 16),
                      isDense: true,
                    ),
                    onChanged: (text) =>
                        setState(() => _filter = text.trim().toLowerCase()),
                  ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (context, index) {
                        final c = shown[index];
                        return CheckboxListTile(
                          key: Key('mock-pick-${c.qualifiedName}'),
                          dense: true,
                          title: Text(c.qualifiedName),
                          subtitle: c.database.isEmpty
                              ? null
                              : Text(c.database),
                          value: _chosen.contains(c),
                          onChanged: (on) => setState(
                            () => on ?? false
                                ? _chosen.add(c)
                                : _chosen.remove(c),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('mock-pick-confirm'),
          onPressed: _chosen.isEmpty
              ? null
              : () => Navigator.of(context).pop(_chosen.toList()),
          child: Text('Add ${_chosen.length}'),
        ),
      ],
    );
  }
}

Future<bool> confirmMockRun(
  BuildContext context, {
  required int totalRows,
  required String connectionName,
  required bool production,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(production ? 'Write to a production connection?' : 'Run?'),
        content: Text(
          'This inserts ${formatCount(totalRows)} generated rows into '
          '"$connectionName". Rows that were committed stay if the run is '
          'cancelled or fails.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            key: const Key('mock-confirm-run'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Generate'),
          ),
        ],
      ),
    ) ??
    false;

Future<void> runMockFlow(
  BuildContext context,
  WidgetRef ref,
  String tabId,
  String connectionId,
) {
  final production = ref.read(mockProductionProvider(connectionId));
  return ref
      .read(mockDataControllerProvider(tabId).notifier)
      .run(
        confirm: (total) => confirmMockRun(
          context,
          totalRows: total,
          connectionName: ref.read(mockConnectionNameProvider(connectionId)),
          production: production,
        ),
      );
}

Future<void> addMockTargetsFlow(
  BuildContext context,
  WidgetRef ref,
  String tabId,
  String connectionId,
) async {
  final controller = ref.read(mockDataControllerProvider(tabId).notifier);
  final picked = await pickMockTargets(
    context,
    ref,
    connectionId,
    already: controller.targetRefs.toSet(),
  );
  if (picked != null && picked.isNotEmpty) await controller.addTargets(picked);
}

Future<void> saveMockSpecFlow(
  BuildContext context,
  WidgetRef ref,
  String tabId,
) async {
  final spec = ref.read(mockDataControllerProvider(tabId)).spec;
  if (spec.targets.isEmpty) return;
  final typed = await promptText(
    context,
    title: 'Save mock data spec',
    label: 'Name',
    initial: 'mock-data',
    confirm: 'Save',
  );
  if (typed == null || !context.mounted) return;
  final name = validMockSpecName(typed);
  if (name == null) {
    _say(
      context,
      'Use letters, digits, spaces, dots, dashes and underscores, '
      'starting with a letter or digit.',
    );
    return;
  }
  final files = ref.read(mockSpecFilesProvider);
  try {
    final path = await files.pathFor(name);
    if (path == null) {
      if (context.mounted) _say(context, 'No workspace folder is available.');
      return;
    }
    await files.write(path, spec);
    if (context.mounted) _say(context, 'Saved ${path.name}');
  } on Object catch (e) {
    if (context.mounted) _say(context, 'Save failed: $e');
  }
}

Future<void> openMockSpecFlow(
  BuildContext context,
  WidgetRef ref,
  String tabId,
) async {
  final files = ref.read(mockSpecFilesProvider);
  final List<FilePath> saved;
  try {
    saved = await files.list();
  } on WorkspaceFailure catch (e) {
    if (context.mounted) _say(context, e.message);
    return;
  }
  if (!context.mounted) return;
  if (saved.isEmpty) {
    _say(context, 'No saved mock data specs in $mockSpecsDir yet.');
    return;
  }
  final picked = await showDialog<FilePath>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('Open mock data spec'),
      children: [
        for (final f in saved)
          SimpleDialogOption(
            key: Key('saved-mock-${f.name}'),
            onPressed: () => Navigator.of(context).pop(f),
            child: Text(mockSpecNameOf(f)),
          ),
      ],
    ),
  );
  if (picked == null || !context.mounted) return;
  try {
    final spec = await files.read(picked);
    await ref.read(mockDataControllerProvider(tabId).notifier).loadSpec(spec);
  } on MockSpecFailure catch (e) {
    if (context.mounted) _say(context, e.message);
  }
}
