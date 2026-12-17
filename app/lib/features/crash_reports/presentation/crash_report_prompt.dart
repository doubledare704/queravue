import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../application/crash_report_store.dart';
import '../application/crash_report_text.dart';
import '../application/open_external.dart';

/// On launch, offers any crash reports written since the last time the user looked.
class CrashReportPrompt extends ConsumerStatefulWidget {
  const CrashReportPrompt({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<CrashReportPrompt> createState() => _CrashReportPromptState();
}

class _CrashReportPromptState extends ConsumerState<CrashReportPrompt> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(unseenCrashReportsProvider).isEmpty) return;
      showDialog<void>(
        context: context,
        builder: (_) => const CrashReportDialog(),
      );
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class CrashReportDialog extends ConsumerWidget {
  const CrashReportDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(crashReportStoreProvider);
    final report = store.joined(ref.read(unseenCrashReportsProvider));
    void dismiss() {
      store.markSeen();
      Navigator.of(context).pop();
    }

    return AlertDialog(
      title: const Text('Queravue closed unexpectedly'),
      content: const Text(
        'A crash report was saved on this computer. It holds the stack '
        'trace and versions only, no queries or data, and nothing was sent '
        'anywhere.',
      ),
      actions: [
        TextButton(
          onPressed: () => Clipboard.setData(ClipboardData(text: report)),
          child: const Text('Copy report'),
        ),
        TextButton(
          onPressed: () =>
              ref.read(openExternalProvider)(githubIssueUri(report).toString()),
          child: const Text('Open a GitHub issue'),
        ),
        TextButton(
          onPressed: ref.read(openCrashReportsFolderProvider),
          child: const Text('Open folder'),
        ),
        FilledButton(onPressed: dismiss, child: const Text('Dismiss')),
      ],
    );
  }
}
