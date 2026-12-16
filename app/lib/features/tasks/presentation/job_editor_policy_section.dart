import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/job_editor_controller.dart';
import '../domain/job_draft.dart';
import '../domain/schedule_presets.dart';
import '../domain/task_models.dart' show JobKind;
import 'channels_dialog.dart';
import 'job_editor_widgets.dart';

class PolicySection extends ConsumerWidget {
  const PolicySection({super.key, required this.request});

  final JobEditorRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(jobEditorControllerProvider(request));
    final controller = ref.read(jobEditorControllerProvider(request).notifier);
    final policy = state.draft.policy;
    final retries = state.draft.kind != JobKind.import;
    final timeoutProblem =
        policy.timeoutSeconds < minTimeoutSeconds ||
        policy.timeoutSeconds > maxTimeoutSeconds;

    return EditorSection(
      title: 'Policy',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('When a run is still going:'),
              SegmentedButton<OverlapChoice>(
                key: const Key('policy-overlap'),
                segments: const [
                  ButtonSegment(
                    value: OverlapChoice.skip,
                    label: Text('Skip the new one'),
                  ),
                  ButtonSegment(
                    value: OverlapChoice.queue,
                    label: Text('Queue one'),
                  ),
                ],
                selected: {policy.overlap},
                onSelectionChanged: (v) =>
                    controller.updatePolicy(policy.copyWith(overlap: v.first)),
              ),
            ],
          ),
          const NoteText(
            'At most 2 runs execute at once, and only one per connection; '
            'others wait their turn.',
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 140,
                child: CommitTextField(
                  key: const Key('policy-timeout'),
                  value: '${policy.timeoutSeconds ~/ 60}',
                  label: 'Timeout (min)',
                  keyboardType: TextInputType.number,
                  errorText: timeoutProblem ? '10 s to 24 h' : null,
                  onChanged: (v) => controller.updatePolicy(
                    policy.copyWith(
                      timeoutSeconds: (int.tryParse(v.trim()) ?? 0) * 60,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 140,
                child: CommitTextField(
                  key: const Key('policy-attempts'),
                  value: '${policy.maxAttempts}',
                  label: 'Attempts',
                  keyboardType: TextInputType.number,
                  onChanged: (v) => controller.updatePolicy(
                    policy.copyWith(
                      maxAttempts: (int.tryParse(v.trim()) ?? 1).clamp(1, 10),
                    ),
                  ),
                ),
              ),
            ],
          ),
          NoteText(
            retries
                ? 'Network, tunnel, keychain and connect timeouts are retried '
                      'with backoff from ${policy.initialBackoffSeconds} s. '
                      'Wrong credentials never are.'
                : 'Imports default to one attempt: a retry could load rows twice.',
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('A run missed while Queravue was off:'),
              SegmentedButton<CatchUpChoice>(
                key: const Key('policy-catchup'),
                segments: const [
                  ButtonSegment(
                    value: CatchUpChoice.runOnce,
                    label: Text('Run once'),
                  ),
                  ButtonSegment(value: CatchUpChoice.skip, label: Text('Skip')),
                ],
                selected: {policy.catchUp},
                onSelectionChanged: (v) =>
                    controller.updatePolicy(policy.copyWith(catchUp: v.first)),
              ),
            ],
          ),
          if (policy.catchUp == CatchUpChoice.runOnce)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  SizedBox(
                    width: 160,
                    child: CommitTextField(
                      key: const Key('policy-window'),
                      value: '${policy.catchUpWindowSeconds ~/ 3600}',
                      label: 'Catch-up window (h)',
                      keyboardType: TextInputType.number,
                      onChanged: (v) => controller.updatePolicy(
                        policy.copyWith(
                          catchUpWindowSeconds:
                              (int.tryParse(v.trim()) ?? 6) * 3600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Timeout ${describeTimeout(policy.timeoutSeconds)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class NotificationsSection extends ConsumerWidget {
  const NotificationsSection({super.key, required this.request});

  final JobEditorRequest request;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(jobEditorControllerProvider(request));
    final controller = ref.read(jobEditorControllerProvider(request).notifier);
    final rules = state.draft.notify;

    Set<NotifyEvent> eventsOf(String channelId) =>
        rules.where((r) => r.channelId == channelId).firstOrNull?.events ??
        const {};

    void toggle(String channelId, NotifyEvent event, bool on) {
      final events = {...eventsOf(channelId)};
      on ? events.add(event) : events.remove(event);
      controller.setNotify([
        for (final r in rules)
          if (r.channelId != channelId) r,
        if (events.isNotEmpty)
          NotifyRuleDraft(channelId: channelId, events: events),
      ]);
    }

    return EditorSection(
      title: 'Notifications',
      trailing: TextButton(
        key: const Key('manage-channels'),
        onPressed: () async {
          await showChannelsDialog(context);
          await controller.reloadChannels();
        },
        child: const Text('Channels…'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (state.channels.isEmpty)
            const NoteText('No channels yet. Add one under Channels…'),
          for (final channel in state.channels)
            Row(
              key: Key('notify-${channel.id}'),
              children: [
                Expanded(child: Text(channel.name)),
                for (final event in NotifyEvent.values)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: FilterChip(
                      key: Key('notify-${channel.id}-${event.name}'),
                      label: Text(switch (event) {
                        NotifyEvent.failure => 'Failure',
                        NotifyEvent.success => 'Success',
                        NotifyEvent.missed => 'Missed',
                      }),
                      selected: eventsOf(channel.id).contains(event),
                      onSelected: (on) => toggle(channel.id, event, on),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
