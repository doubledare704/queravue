import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/job_editor_controller.dart';
import '../domain/job_draft.dart';
import '../domain/schedule_presets.dart';
import '../domain/task_models.dart';
import 'job_editor_widgets.dart';

class TriggersSection extends ConsumerWidget {
  const TriggersSection({super.key, required this.request});

  final JobEditorRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(jobEditorControllerProvider(request));
    final controller = ref.read(jobEditorControllerProvider(request).notifier);
    final preview = state.preview;
    return EditorSection(
      title: 'Triggers',
      trailing: PopupMenuButton<TriggerKind>(
        key: const Key('trigger-add'),
        tooltip: 'Add trigger',
        icon: const Icon(Icons.add),
        enabled: state.draft.triggers.length < state.capabilities.maxTriggers,
        onSelected: controller.addTrigger,
        itemBuilder: (_) => const [
          PopupMenuItem(value: TriggerKind.cron, child: Text('Cron')),
          PopupMenuItem(value: TriggerKind.interval, child: Text('Interval')),
          PopupMenuItem(value: TriggerKind.once, child: Text('Once')),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.draft.triggers.isEmpty)
            const NoteText('No triggers: the job runs only with Run now.'),
          for (final trigger in state.draft.triggers)
            _TriggerCard(
              key: Key('trigger-${trigger.id}'),
              trigger: trigger,
              minInterval: state.capabilities.minIntervalSeconds,
              onChanged: controller.updateTrigger,
              onRemove: () => controller.removeTrigger(trigger.id),
            ),
          if (preview?.error != null)
            NoteText(
              key: const Key('schedule-error'),
              preview!.error!.message,
              isError: true,
            ),
          if (preview != null &&
              preview.error == null &&
              preview.fires.isNotEmpty)
            _FirePreview(preview: preview, draft: state.draft),
        ],
      ),
    );
  }
}

class _TriggerCard extends StatelessWidget {
  const _TriggerCard({
    super.key,
    required this.trigger,
    required this.minInterval,
    required this.onChanged,
    required this.onRemove,
  });

  final TriggerModel trigger;
  final int minInterval;
  final ValueChanged<TriggerModel> onChanged;
  final VoidCallback onRemove;

  TriggerModel _with({
    bool? enabled,
    String? expression,
    String? timeZone,
    int? everySeconds,
    DateTime? at,
  }) => TriggerModel(
    id: trigger.id,
    enabled: enabled ?? trigger.enabled,
    kind: trigger.kind,
    expression: expression ?? trigger.expression,
    timeZone: timeZone ?? trigger.timeZone,
    everySeconds: everySeconds ?? trigger.everySeconds,
    at: at ?? trigger.at,
  );

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(switch (trigger.kind) {
                  TriggerKind.cron => 'Cron',
                  TriggerKind.interval => 'Every',
                  TriggerKind.once => 'Once',
                }),
                const Spacer(),
                Semantics(
                  label: 'Trigger enabled',
                  child: Switch(
                    value: trigger.enabled,
                    onChanged: (v) => onChanged(_with(enabled: v)),
                  ),
                ),
                IconButton(
                  key: Key('trigger-remove-${trigger.id}'),
                  tooltip: 'Remove trigger',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: onRemove,
                ),
              ],
            ),
            switch (trigger.kind) {
              TriggerKind.cron => _cron(),
              TriggerKind.interval => _interval(),
              TriggerKind.once => _once(context),
            },
          ],
        ),
      ),
    );
  }

  Widget _cron() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 8,
        children: [
          for (final preset in schedulePresets)
            ActionChip(
              key: Key('preset-${preset.expression}'),
              label: Text(preset.label),
              onPressed: () => onChanged(_with(expression: preset.expression)),
            ),
        ],
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            flex: 2,
            child: CommitTextField(
              key: Key('cron-${trigger.id}'),
              value: trigger.expression,
              label: 'Cron expression',
              hint: '0 2 * * *',
              onChanged: (v) => onChanged(_with(expression: v)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: Autocomplete<String>(
              key: Key('zone-${trigger.id}'),
              initialValue: TextEditingValue(text: trigger.timeZone),
              optionsBuilder: (v) => commonTimeZones.where(
                (z) => z.toLowerCase().contains(v.text.toLowerCase()),
              ),
              onSelected: (z) => onChanged(_with(timeZone: z)),
              fieldViewBuilder: (context, controller, focus, onSubmit) =>
                  TextField(
                    controller: controller,
                    focusNode: focus,
                    onChanged: (v) => onChanged(_with(timeZone: v)),
                    decoration: const InputDecoration(
                      labelText: 'Time zone',
                      hintText: 'Europe/Kyiv',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
            ),
          ),
        ],
      ),
    ],
  );

  Widget _interval() => Row(
    children: [
      SizedBox(
        width: 120,
        child: CommitTextField(
          key: Key('interval-${trigger.id}'),
          value: '${trigger.everySeconds ~/ 60}',
          label: 'Minutes',
          keyboardType: TextInputType.number,
          errorText: trigger.everySeconds < minInterval
              ? 'At least ${minInterval ~/ 60} min'
              : null,
          onChanged: (v) => onChanged(
            _with(everySeconds: (int.tryParse(v.trim()) ?? 0) * 60),
          ),
        ),
      ),
      const SizedBox(width: 8),
      const Text('Fixed rate from now; DST does not move it.'),
    ],
  );

  Widget _once(BuildContext context) {
    final at = trigger.at?.toLocal();
    return Row(
      children: [
        Text(at == null ? 'Not set' : at.toString().substring(0, 16)),
        const SizedBox(width: 8),
        OutlinedButton(
          key: Key('once-pick-${trigger.id}'),
          onPressed: () async {
            final base = at ?? DateTime.now();
            final date = await showDatePicker(
              context: context,
              initialDate: base,
              firstDate: DateTime.now().subtract(const Duration(days: 1)),
              lastDate: DateTime.now().add(const Duration(days: 3650)),
            );
            if (date == null || !context.mounted) return;
            final time = await showTimePicker(
              context: context,
              initialTime: TimeOfDay.fromDateTime(base),
            );
            if (time == null) return;
            onChanged(
              _with(
                at: DateTime(
                  date.year,
                  date.month,
                  date.day,
                  time.hour,
                  time.minute,
                ),
              ),
            );
          },
          child: const Text('Pick time…'),
        ),
      ],
    );
  }
}

class _FirePreview extends StatelessWidget {
  const _FirePreview({required this.preview, required this.draft});

  final SchedulePreviewModel preview;
  final JobDraft draft;

  @override
  Widget build(BuildContext context) {
    final fires = preview.fires.take(5).toList();
    final theme = Theme.of(context);
    return Column(
      key: const Key('schedule-preview'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Next runs', style: theme.textTheme.labelLarge),
        for (final fire in fires)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    fire.localText.isEmpty
                        ? fire.at.toLocal().toString()
                        : fire.localText,
                  ),
                ),
                Text(
                  formatUtcOffset(fire.utcOffsetSeconds),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
