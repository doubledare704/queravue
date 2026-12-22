import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/run_log_controller.dart';
import '../domain/task_models.dart';
import '../../../shared/theme.dart';

const logRowHeight = 18.0;

class RunLogView extends ConsumerStatefulWidget {
  const RunLogView({super.key, required this.runId});

  final String runId;

  @override
  ConsumerState<RunLogView> createState() => _RunLogViewState();
}

class _RunLogViewState extends ConsumerState<RunLogView> {
  final _scroll = ScrollController();
  bool _following = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_trackFollowing);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _trackFollowing() {
    if (!_scroll.hasClients) return;
    final atTail =
        _scroll.position.pixels >= _scroll.position.maxScrollExtent - 4;
    if (atTail != _following) setState(() => _following = atTail);
  }

  void _jumpToTail() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = runLogProvider(widget.runId);
    final log = ref.watch(provider);
    final controller = ref.read(provider.notifier);
    ref.listen(provider.select((s) => s.rows.length), (_, _) {
      if (_following && !ref.read(provider).paused) _jumpToTail();
    });
    final theme = Theme.of(context);
    final mono = theme.textTheme.bodySmall?.copyWith(
      fontFamily: 'monospace',
      height: 1.0,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            children: [
              Text('Log', style: theme.textTheme.titleSmall),
              const SizedBox(width: 8),
              if (log.reconnecting)
                Text(
                  'Reconnecting…',
                  key: const Key('log-reconnecting'),
                  style: theme.textTheme.labelSmall,
                ),
              if (log.paused)
                Text(
                  'Paused · ${log.held} new',
                  key: const Key('log-paused'),
                  style: theme.textTheme.labelSmall,
                ),
              const Spacer(),
              if (!_following && !log.paused)
                TextButton(
                  key: const Key('log-jump-tail'),
                  onPressed: () {
                    setState(() => _following = true);
                    _jumpToTail();
                  },
                  child: const Text('Follow'),
                ),
              IconButton(
                key: const Key('log-pause'),
                tooltip: log.paused ? 'Resume' : 'Pause',
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                onPressed: log.paused ? controller.resume : controller.pause,
                icon: Icon(log.paused ? Icons.play_arrow : Icons.pause),
              ),
              IconButton(
                key: const Key('log-copy'),
                tooltip: 'Copy log',
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                onPressed: () => Clipboard.setData(
                  ClipboardData(text: controller.copyText()),
                ),
                icon: const Icon(Icons.copy_all_outlined),
              ),
            ],
          ),
        ),
        Expanded(
          child: log.rows.isEmpty
              ? const Center(key: Key('log-empty'), child: Text('No log lines'))
              : ListView.builder(
                  key: const Key('log-list'),
                  controller: _scroll,
                  itemExtent: scaledExtent(context, logRowHeight),
                  itemCount: log.rows.length,
                  itemBuilder: (context, i) {
                    final row = log.rows[i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Text(
                        row.text,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: mono?.copyWith(
                          color: switch (row.level) {
                            LogLevel.error => theme.colorScheme.error,
                            LogLevel.warn => Colors.orange,
                            LogLevel.info => null,
                          },
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
