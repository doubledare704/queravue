import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/channels_controller.dart';
import '../domain/job_draft.dart';
import 'job_editor_widgets.dart';

Future<void> showChannelsDialog(BuildContext context) =>
    showDialog<void>(context: context, builder: (_) => const ChannelsDialog());

String channelTypeLabel(ChannelType type) => switch (type) {
  ChannelType.desktop => 'Desktop',
  ChannelType.webhook => 'Webhook',
  ChannelType.slack => 'Slack',
};

class ChannelsDialog extends ConsumerWidget {
  const ChannelsDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(channelsControllerProvider);
    final controller = ref.read(channelsControllerProvider.notifier);
    return AlertDialog(
      key: const Key('channels-dialog'),
      title: const Text('Notification channels'),
      content: SizedBox(
        width: 560,
        height: 380,
        child: state.loading
            ? const Center(child: CircularProgressIndicator())
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (state.failure != null)
                    NoteText(state.failure!.message, isError: true),
                  if (state.channels.isEmpty)
                    const Expanded(
                      child: Center(child: Text('No channels yet')),
                    ),
                  if (state.channels.isNotEmpty)
                    Expanded(
                      child: ListView(
                        children: [
                          for (final channel in state.channels)
                            ListTile(
                              key: Key('channel-${channel.id}'),
                              title: Text(channel.name),
                              subtitle: Text(
                                state.testResults[channel.id] ??
                                    channelTypeLabel(channel.type),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextButton(
                                    key: Key('channel-test-${channel.id}'),
                                    onPressed:
                                        state.testing.contains(channel.id)
                                        ? null
                                        : () => controller.test(channel.id),
                                    child: Text(
                                      state.testing.contains(channel.id)
                                          ? 'Testing…'
                                          : 'Test',
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Edit',
                                    icon: const Icon(Icons.edit, size: 18),
                                    onPressed: () => _edit(context, channel),
                                  ),
                                  IconButton(
                                    key: Key('channel-delete-${channel.id}'),
                                    tooltip: 'Delete',
                                    icon: const Icon(Icons.delete, size: 18),
                                    onPressed: () =>
                                        controller.delete(channel.id),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
      actions: [
        TextButton(
          key: const Key('channel-add'),
          onPressed: () => _edit(context, null),
          child: const Text('Add channel…'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }

  Future<void> _edit(BuildContext context, ChannelModel? channel) =>
      showDialog<void>(
        context: context,
        builder: (_) => ChannelEditorDialog(channel: channel),
      );
}

class ChannelEditorDialog extends ConsumerStatefulWidget {
  const ChannelEditorDialog({super.key, this.channel});

  final ChannelModel? channel;

  @override
  ConsumerState<ChannelEditorDialog> createState() =>
      _ChannelEditorDialogState();
}

class _ChannelEditorDialogState extends ConsumerState<ChannelEditorDialog> {
  late String _name = widget.channel?.name ?? '';
  late ChannelType _type = widget.channel?.type ?? ChannelType.desktop;
  late bool _includeError = widget.channel?.includeErrorMessage ?? false;
  String _url = '';
  String _secret = '';
  String? _error;
  bool _saving = false;

  bool get _needsUrl => _type != ChannelType.desktop;

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final failure = await ref
        .read(channelsControllerProvider.notifier)
        .save(
          ChannelModel(
            id: widget.channel?.id ?? '',
            name: _name,
            type: _type,
            includeErrorMessage: _includeError,
          ),
          ChannelSecretsInput(url: _url, signingSecret: _secret),
        );
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _saving = false;
        _error = failure.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.channel;
    return AlertDialog(
      key: const Key('channel-editor'),
      title: Text(existing == null ? 'Add channel' : 'Edit channel'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CommitTextField(
              key: const Key('channel-name'),
              value: _name,
              label: 'Name',
              onChanged: (v) => setState(() => _name = v),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<ChannelType>(
              isExpanded: true,
              key: const Key('channel-type'),
              initialValue: _type,
              decoration: const InputDecoration(
                labelText: 'Type',
                isDense: true,
                border: OutlineInputBorder(),
              ),
              items: [
                for (final t in ChannelType.values)
                  DropdownMenuItem(value: t, child: Text(channelTypeLabel(t))),
              ],
              onChanged: existing != null
                  ? null
                  : (t) => setState(() => _type = t ?? _type),
            ),
            if (_needsUrl) ...[
              const SizedBox(height: 8),
              CommitTextField(
                key: const Key('channel-url'),
                value: _url,
                label: existing?.hasUrl ?? false
                    ? 'URL (stored; leave empty to keep)'
                    : 'URL (https)',
                onChanged: (v) => _url = v,
              ),
            ],
            if (_type == ChannelType.webhook) ...[
              const SizedBox(height: 8),
              CommitTextField(
                key: const Key('channel-secret'),
                value: _secret,
                label: existing?.hasSigningSecret ?? false
                    ? 'Signing secret (stored; leave empty to keep)'
                    : 'Signing secret (optional)',
                onChanged: (v) => _secret = v,
              ),
              CheckboxListTile(
                key: const Key('channel-include-error'),
                contentPadding: EdgeInsets.zero,
                title: const Text('Include the redacted error message'),
                value: _includeError,
                onChanged: (v) => setState(() => _includeError = v ?? false),
              ),
            ],
            if (_error != null) NoteText(_error!, isError: true),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          key: const Key('channel-save'),
          onPressed: _saving || _name.trim().isEmpty ? null : _save,
          child: const Text('Save'),
        ),
      ],
    );
  }
}
