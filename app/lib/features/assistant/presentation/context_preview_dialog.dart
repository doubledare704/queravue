import 'package:material_ui/material_ui.dart';

import '../data/assistant_repository.dart';
import '../domain/assistant_models.dart';

/// Shows exactly what Generate would send. With [confirm] the user can send
/// or back out; the result is true only for Send.
Future<bool> showContextPreview(
  BuildContext context,
  AssistantRepository repository,
  AssistantAsk ask, {
  required bool confirm,
}) async {
  final ContextPreview preview;
  try {
    preview = await repository.previewContext(ask);
  } on AssistantFailure catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
    return false;
  }
  if (!context.mounted) return false;
  final sent = await showDialog<bool>(
    context: context,
    builder: (_) => _PreviewDialog(preview: preview, confirm: confirm),
  );
  return sent ?? false;
}

class _PreviewDialog extends StatelessWidget {
  const _PreviewDialog({required this.preview, required this.confirm});

  final ContextPreview preview;
  final bool confirm;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AlertDialog(
      key: const Key('assistant-preview'),
      title: const Text('What will be sent'),
      content: SizedBox(
        width: 640,
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              preview.local
                  ? 'Local provider: nothing leaves this machine. '
                        '~${preview.estimatedTokens} tokens.'
                  : 'Sent to the provider: schema names and types, the query '
                        'text, the error and the plan. Never row values or '
                        'connection details. ~${preview.estimatedTokens} tokens.',
              style: text.bodySmall,
            ),
            const SizedBox(height: 8),
            Expanded(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final s in preview.sections) ...[
                      Text(s.title, style: text.titleSmall),
                      SelectableText(
                        s.text,
                        style: text.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const Key('assistant-preview-close'),
          onPressed: () => Navigator.pop(context, false),
          child: Text(confirm ? 'Cancel' : 'Close'),
        ),
        if (confirm)
          FilledButton(
            key: const Key('assistant-preview-send'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Send'),
          ),
      ],
    );
  }
}
