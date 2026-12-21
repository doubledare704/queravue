import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:re_editor/re_editor.dart';

import '../../assistant/application/assistant_panel_controller.dart';
import '../../assistant/presentation/assistant_entry_points.dart';
import '../../assistant/presentation/assistant_panel.dart';
import '../../dashboard/application/dashboard_tab_opener.dart';
import '../../dashboard/presentation/dashboard_flows.dart';
import '../../explain/presentation/explain_menu.dart';
import '../../tasks/presentation/schedule_button.dart';
import '../../../shared/panes/editor_over_output.dart';
import '../../../shared/shortcuts.dart';
import '../../connections/application/connection_session.dart';
import '../../grid/presentation/result_grid.dart';
import '../../query_builder/application/sql_query_builder_controller.dart';
import '../../transfer/domain/transfer_models.dart';
import '../../transfer/presentation/export_dialog.dart';
import '../../query_builder/domain/sql_query_models.dart';
import '../../query_builder/presentation/sql_query_builder_view.dart';
import '../application/editor_tabs.dart';
import '../application/query_run.dart';
import '../domain/query_models.dart';
import '../domain/text_offsets.dart';
import 'sql_editor.dart';
import '../../../shared/theme.dart';

/// One editor tab: run bar, SQL editor and the result area under it.
class QueryTabView extends ConsumerStatefulWidget {
  const QueryTabView({super.key, required this.tab});

  final EditorTab tab;

  @override
  ConsumerState<QueryTabView> createState() => _QueryTabViewState();
}

class _QueryTabViewState extends ConsumerState<QueryTabView> {
  @override
  Widget build(BuildContext context) {
    final run = ref.watch(queryRunProvider(widget.tab.id));
    final tabs = ref.read(editorTabsProvider.notifier);
    final canBuild = ref.watch(
      connectionHasSqlQueryBuilderProvider(widget.tab.connectionId),
    );
    final qb = ref.watch(sqlQueryBuilderProvider(widget.tab.id));
    final qbController = ref.read(
      sqlQueryBuilderProvider(widget.tab.id).notifier,
    );

    ref.listen(sqlQueryBuilderProvider(widget.tab.id), (prev, next) {
      final offset = next.editorUnsupportedOffset;
      if (!next.inBuilderMode &&
          next.editorUnsupportedMessage != null &&
          offset != null &&
          (prev?.editorUnsupportedMessage != next.editorUnsupportedMessage ||
              prev?.editorUnsupportedOffset != offset)) {
        final utf16 = utf8ByteOffsetToUtf16(widget.tab.controller.text, offset);
        final (line, col) = positionOfOffset(widget.tab.controller.text, utf16);
        widget.tab.controller.selection = CodeLineSelection.collapsed(
          index: line,
          offset: col,
        );
      }
    });

    if (canBuild && qb.inBuilderMode) {
      return SqlQueryBuilderView(tab: widget.tab);
    }

    final assistantOpen = ref.watch(
      assistantPanelProvider(widget.tab.id).select((s) => s.open),
    );
    final cs = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _RunBar(
          run: run,
          onRun: () =>
              unawaited(tabs.run(widget.tab.id, ExecuteMode.statementAtCursor)),
          onRunAll: () => unawaited(tabs.run(widget.tab.id, ExecuteMode.all)),
          onCancel: () => unawaited(tabs.cancel(widget.tab.id)),
          explain: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExplainMenu(tab: widget.tab),
              ScheduleButton(tab: widget.tab),
              AssistantToggle(tab: widget.tab),
            ],
          ),
          onOpenBuilder: canBuild
              ? () => unawaited(
                  qbController.openFromEditor(widget.tab.controller.text),
                )
              : null,
          onSaveAsTile: ref.watch(dashboardsAvailableProvider)
              ? () => unawaited(saveEditorAsTileFlow(context, ref, widget.tab))
              : null,
        ),
        const Divider(height: 1),
        if (qb.editorUnsupportedMessage != null)
          Material(
            key: const Key('qb-unsupported-banner'),
            color: cs.errorContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 16,
                    color: cs.onErrorContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Cannot open in visual builder: ${qb.editorUnsupportedMessage}',
                      style: textTheme.bodySmall?.copyWith(
                        color: cs.onErrorContainer,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const Key('qb-unsupported-dismiss'),
                    tooltip: 'Dismiss',
                    visualDensity: VisualDensity.compact,
                    iconSize: 16,
                    icon: const Icon(Icons.close),
                    onPressed: qbController.dismissUnsupportedMessage,
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: Row(
            children: [
              Expanded(
                child: EditorOverOutput(
                  editor: SqlEditor(tab: widget.tab),
                  output: QueryResultArea(tabId: widget.tab.id, run: run),
                ),
              ),
              if (assistantOpen) ...[
                const VerticalDivider(width: 1),
                SizedBox(width: 360, child: AssistantPanel(tab: widget.tab)),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _RunBar extends StatelessWidget {
  const _RunBar({
    required this.run,
    required this.onRun,
    required this.onRunAll,
    required this.onCancel,
    this.onOpenBuilder,
    this.onSaveAsTile,
    required this.explain,
  });

  final QueryRunState run;
  final VoidCallback onRun;
  final VoidCallback onRunAll;
  final VoidCallback onCancel;
  final VoidCallback? onOpenBuilder;
  final VoidCallback? onSaveAsTile;
  final Widget explain;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => _build(context, compact: box.maxWidth < 660),
  );

  Widget _build(BuildContext context, {required bool compact}) {
    final text = Theme.of(context).textTheme;
    return SizedBox(
      height: scaledExtent(context, 40),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            if (!run.busy) ...[
              FilledButton.icon(
                key: const Key('run-button'),
                onPressed: onRun,
                icon: const Icon(Icons.play_arrow, size: 18),
                label: Text(compact ? 'Run' : 'Run  $primaryLabel↵'),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: const Key('run-all-button'),
                onPressed: onRunAll,
                child: Text(compact ? 'Run all' : 'Run all  $primaryLabel⇧↵'),
              ),
            ] else
              FilledButton.icon(
                key: const Key('cancel-button'),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.error,
                  foregroundColor: Theme.of(context).colorScheme.onError,
                ),
                onPressed: run.cancelling ? null : onCancel,
                icon: const Icon(Icons.stop, size: 18),
                label: Text(
                  run.cancelling
                      ? 'Cancelling…'
                      : compact
                      ? 'Cancel'
                      : 'Cancel  Esc',
                ),
              ),
            explain,
            if (onSaveAsTile != null)
              IconButton(
                key: const Key('save-as-tile-button'),
                tooltip: 'Save as tile to dashboard…',
                onPressed: onSaveAsTile,
                icon: const Icon(Icons.add_chart, size: 18),
              ),
            if (onOpenBuilder != null) ...[
              const SizedBox(width: 8),
              compact
                  ? IconButton(
                      key: const Key('toggle-query-builder-button'),
                      tooltip: 'Visual builder',
                      onPressed: onOpenBuilder,
                      icon: const Icon(Icons.view_quilt_outlined, size: 18),
                    )
                  : OutlinedButton.icon(
                      key: const Key('toggle-query-builder-button'),
                      onPressed: onOpenBuilder,
                      icon: const Icon(Icons.view_quilt_outlined, size: 16),
                      label: const Text('Visual builder'),
                    ),
            ],
            const SizedBox(width: 12),
            ElapsedText(
              startedAt: run.startedAt,
              running: run.busy,
              finalDuration: run.totalDuration,
            ),
            Expanded(
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  run.serverLabel,
                  style: text.labelSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Elapsed time of the current run, ticking while it runs and showing the
/// final duration afterwards.
class ElapsedText extends StatefulWidget {
  const ElapsedText({
    super.key,
    required this.startedAt,
    required this.running,
    required this.finalDuration,
  });

  final DateTime? startedAt;
  final bool running;
  final Duration finalDuration;

  @override
  State<ElapsedText> createState() => _ElapsedTextState();
}

class _ElapsedTextState extends State<ElapsedText> {
  Timer? _timer;
  Duration _ticked = Duration.zero;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(ElapsedText old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (widget.running && _timer == null) {
      _ticked = Duration.zero;
      _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
        setState(() => _ticked += const Duration(milliseconds: 100));
      });
    } else if (!widget.running) {
      _timer?.cancel();
      _timer = null;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final start = widget.startedAt;
    final Duration d;
    if (widget.running && start != null) {
      // Wall clock, but never behind the ticks (a paused clock in tests).
      final wall = DateTime.now().difference(start);
      d = wall > _ticked ? wall : _ticked;
    } else {
      d = widget.finalDuration;
    }
    if (start == null) return const SizedBox.shrink();
    return Text(
      formatElapsed(d),
      key: const Key('elapsed'),
      style: Theme.of(context).textTheme.labelMedium,
    );
  }
}

/// `0.4 s`, `12.3 s`, `2 m 05 s`.
String formatElapsed(Duration d) {
  if (d.inMinutes >= 1) {
    return '${d.inMinutes} m ${(d.inSeconds % 60).toString().padLeft(2, '0')} s';
  }
  return '${(d.inMilliseconds / 1000).toStringAsFixed(1)} s';
}

class QueryResultArea extends ConsumerWidget {
  const QueryResultArea({
    super.key,
    required this.tabId,
    required this.run,
    this.idleHint,
  });

  final String tabId;
  final QueryRunState run;
  final String? idleHint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final active = run.active;
    final children = <Widget>[];

    if (run.results.length > 1) {
      children.add(
        SizedBox(
          height: scaledExtent(context, 36),
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              for (var i = 0; i < run.results.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 6, top: 4, bottom: 4),
                  child: ChoiceChip(
                    key: Key('result-chip-$i'),
                    label: Text(_chipLabel(run, i)),
                    selected: i == run.activeResult,
                    onSelected: (_) => ref
                        .read(queryRunProvider(tabId).notifier)
                        .selectResult(i),
                  ),
                ),
            ],
          ),
        ),
      );
    }
    final message = run.message;
    if (message != null) {
      final isError = run.phase == RunPhase.failed;
      children.add(
        Container(
          key: const Key('run-message'),
          color: isError ? cs.errorContainer : cs.surfaceContainerHigh,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: SelectableText(
                  message,
                  style: text.bodySmall!.copyWith(
                    color: isError ? cs.onErrorContainer : cs.onSurface,
                  ),
                ),
              ),
              if (isError) FixWithAssistantButton(tabId: tabId),
            ],
          ),
        ),
      );
    }
    if (active != null && active.notices.isNotEmpty) {
      children.add(
        Container(
          color: cs.surfaceContainerLow,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: SelectableText(
            active.notices.join('\n'),
            style: text.bodySmall,
          ),
        ),
      );
    }

    Widget body;
    if (active != null && active.resultId != null && active.hasRows) {
      body = ResultGrid(
        key: ValueKey(active.resultId),
        resultId: active.resultId!,
        onExport: () => unawaited(
          showExportDialog(
            context,
            ResultExportSource(title: 'result', resultId: active.resultId!),
          ),
        ),
        onChart: ref.watch(dashboardsAvailableProvider)
            ? () => unawaited(chartResultFlow(context, ref, tabId))
            : null,
      );
    } else if (active != null && run.phase == RunPhase.finished) {
      body = Center(
        child: Text(
          'OK · ${active.rowsAffected} rows affected',
          key: const Key('rows-affected'),
          style: text.bodyMedium,
        ),
      );
    } else if (run.phase == RunPhase.idle) {
      body = Center(
        child: Text(
          idleHint ?? 'Run a statement with $primaryLabel↵',
          style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
        ),
      );
    } else {
      body = const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...children,
        Expanded(child: body),
      ],
    );
  }

  String _chipLabel(QueryRunState run, int i) {
    final r = run.results[i];
    final what = r.errorMessage != null
        ? 'error'
        : r.hasRows
        ? '${r.rowsSpooled} rows'
        : '${r.rowsAffected} affected';
    return '${r.index + 1}: $what';
  }
}
