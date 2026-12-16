import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/application/workspace_controller.dart';
import '../application/job_editor_controller.dart';
import 'job_editor_widgets.dart';

class ScriptSection extends ConsumerWidget {
  const ScriptSection({super.key, required this.request});

  final JobEditorRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(jobEditorControllerProvider(request));
    final controller = ref.read(jobEditorControllerProvider(request).notifier);
    final script = state.draft.script;
    final roots = ref.watch(workspaceProvider.select((s) => s.roots));
    final effects = state.validation?.effects ?? const <String>[];

    return EditorSection(
      title: 'Script',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            key: const Key('script-source'),
            segments: const [
              ButtonSegment(value: true, label: Text('Workspace file')),
              ButtonSegment(value: false, label: Text('Inline text')),
            ],
            selected: {script.fromFile},
            onSelectionChanged: (v) =>
                controller.updateScript(script.copyWith(fromFile: v.first)),
          ),
          const SizedBox(height: 8),
          if (script.fromFile)
            Row(
              children: [
                SizedBox(
                  width: 180,
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    key: const Key('script-root'),
                    initialValue: roots.any((r) => r.id == script.rootId)
                        ? script.rootId
                        : null,
                    decoration: const InputDecoration(
                      labelText: 'Workspace',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final r in roots)
                        DropdownMenuItem(value: r.id, child: Text(r.name)),
                    ],
                    onChanged: (id) => controller.updateScript(
                      script.copyWith(rootId: id ?? ''),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CommitTextField(
                    key: const Key('script-path'),
                    value: script.path,
                    label: 'File path',
                    hint: 'reports/nightly.sql',
                    onChanged: (v) =>
                        controller.updateScript(script.copyWith(path: v)),
                  ),
                ),
              ],
            )
          else
            CommitTextField(
              key: const Key('script-text'),
              value: script.inlineText,
              label: 'Script',
              maxLines: 6,
              onChanged: (v) =>
                  controller.updateScript(script.copyWith(inlineText: v)),
            ),
          SwitchListTile(
            key: const Key('script-allow-writes'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Allow statements that write'),
            subtitle: Text(
              state.production
                  ? 'Production connection: read-only unless you allow writes.'
                  : 'Off makes the run fail on the first write.',
            ),
            value: script.allowWrites,
            onChanged: (v) =>
                controller.updateScript(script.copyWith(allowWrites: v)),
          ),
          if (effects.isNotEmpty)
            Column(
              key: const Key('script-classification'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Core classified the script as:',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                for (final effect in effects)
                  Text(
                    '• $effect',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
