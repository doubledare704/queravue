import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../shared/app_version.dart';
import '../application/updater_status.dart';
import '../data/updater.dart';

/// Asks once whether to check for updates (ADR 0045).
class UpdateCheckPrompt extends ConsumerStatefulWidget {
  const UpdateCheckPrompt({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<UpdateCheckPrompt> createState() => _UpdateCheckPromptState();
}

class _UpdateCheckPromptState extends ConsumerState<UpdateCheckPrompt> {
  @override
  void initState() {
    super.initState();
    _ask();
  }

  Future<void> _ask() async {
    final status = await ref.read(updaterStatusProvider.future);
    if (!mounted || status == null || status.automaticChecks != null) return;
    final enabled = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Check for updates daily?'),
        content: const Text('It sends only the app version and OS.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('No'),
          ),
          FilledButton(
            autofocus: true,
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );
    if (!mounted || enabled == null) return;
    await ref.read(setAutomaticUpdateChecksProvider)(enabled);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

Future<void> showUpdatesDialog(BuildContext context, WidgetRef ref) =>
    showDialog<void>(context: context, builder: (_) => const UpdatesDialog());

class UpdatesDialog extends ConsumerWidget {
  const UpdatesDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(updaterStatusProvider).value;
    return AlertDialog(
      title: const Text('Updates'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Queravue $appVersion'),
            if (status == null)
              const Text('This build does not update itself.')
            else ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Check for updates daily'),
                subtitle: const Text('Sends only the app version and OS.'),
                value: status.automaticChecks ?? false,
                onChanged: ref.read(setAutomaticUpdateChecksProvider),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Include beta versions'),
                subtitle: const Text(
                  'Release candidates, before they are final.',
                ),
                value: status.beta,
                onChanged: ref.read(setBetaUpdatesProvider),
              ),
            ],
          ],
        ),
      ),
      actions: [
        if (status != null)
          TextButton(
            onPressed: ref.read(updaterProvider).checkNow,
            child: const Text('Check now'),
          ),
        FilledButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
