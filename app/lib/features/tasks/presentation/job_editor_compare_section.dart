import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connections_controller.dart';
import '../application/job_editor_controller.dart';
import 'job_editor_widgets.dart';

class CompareSection extends ConsumerWidget {
  const CompareSection({super.key, required this.request});

  final JobEditorRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(jobEditorControllerProvider(request));
    final controller = ref.read(jobEditorControllerProvider(request).notifier);
    final compare = state.draft.compare;
    final connections =
        ref.watch(connectionsControllerProvider).value ?? const [];

    return EditorSection(
      title: 'Compare',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const NoteText(
            'The connection above is the source. Each run records the counts '
            'of differences, never the rows themselves.',
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            isExpanded: true,
            key: const Key('compare-job-target'),
            initialValue:
                connections.any((c) => c.id == compare.targetConnectionId)
                ? compare.targetConnectionId
                : null,
            decoration: const InputDecoration(
              labelText: 'Compare against (target)',
              isDense: true,
              border: OutlineInputBorder(),
            ),
            items: [
              for (final c in connections)
                DropdownMenuItem(value: c.id, child: Text(c.name)),
            ],
            onChanged: (id) {
              if (id != null) {
                controller.updateCompare(
                  id == compare.targetConnectionId
                      ? compare
                      : compare.copyWith(
                          targetConnectionId: id,
                          targetDatabase: '',
                          pairs: const [],
                        ),
                );
              }
            },
          ),
          CheckboxListTile(
            key: const Key('compare-job-schema'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Schema'),
            value: compare.schema,
            onChanged: (v) =>
                controller.updateCompare(compare.copyWith(schema: v)),
          ),
          CheckboxListTile(
            key: const Key('compare-job-data'),
            contentPadding: EdgeInsets.zero,
            title: Text('Data (${compare.pairs.length} table pairs)'),
            value: compare.data,
            onChanged: (v) =>
                controller.updateCompare(compare.copyWith(data: v)),
          ),
          Row(
            children: [
              const Text('Notify above'),
              const SizedBox(width: 8),
              SizedBox(
                width: 96,
                child: CommitTextField(
                  key: const Key('compare-job-threshold'),
                  value: compare.driftThreshold == 0
                      ? ''
                      : '${compare.driftThreshold}',
                  hint: 'any',
                  keyboardType: TextInputType.number,
                  onChanged: (v) => controller.updateCompare(
                    compare.copyWith(
                      driftThreshold: max(0, int.tryParse(v.trim()) ?? 0),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text('differences'),
            ],
          ),
          SwitchListTile(
            key: const Key('compare-job-notify'),
            contentPadding: EdgeInsets.zero,
            title: const Text('Notify when drift is found'),
            value: compare.notifyOnDrift,
            onChanged: (v) =>
                controller.updateCompare(compare.copyWith(notifyOnDrift: v)),
          ),
        ],
      ),
    );
  }
}
