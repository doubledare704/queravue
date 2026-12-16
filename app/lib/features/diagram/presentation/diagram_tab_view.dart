import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/shortcuts.dart';
import '../../compare/application/compare_actions.dart';
import '../../compare/application/compare_capabilities.dart';
import '../../compare/domain/compare_models.dart';
import '../../connections/application/connection_session.dart';
import '../../editor/application/editor_tabs.dart';
import '../../schema/domain/schema_models.dart';
import '../application/diagram_controller.dart';
import '../data/diagram_files.dart';
import '../data/export_target.dart';
import 'diagram_canvas.dart';
import 'diagram_flows.dart';

/// A schema as an entity-relationship diagram: toolbar and canvas, or the
/// loading, failed and empty states.
class DiagramTabView extends ConsumerStatefulWidget {
  const DiagramTabView({super.key, required this.tab});

  final EditorTab tab;

  @override
  ConsumerState<DiagramTabView> createState() => _DiagramTabViewState();
}

class _DiagramTabViewState extends ConsumerState<DiagramTabView> {
  final _canvas = GlobalKey<DiagramCanvasState>();
  final _scale = ValueNotifier<double>(1);

  @override
  void dispose() {
    _scale.dispose();
    super.dispose();
  }

  void _openTable(DiagramReady ready, String name) {
    if (ready.draft.table(name) != null) {
      unawaited(editDraftTableFlow(context, ref, widget.tab.id, name));
      return;
    }
    final table = ready.graph.tables.where((t) => t.name == name).firstOrNull;
    final tabs = ref.read(editorTabsProvider.notifier);
    if (table != null && table.isExternal) {
      tabs.openDiagram(
        widget.tab.connectionId,
        database: widget.tab.tableRef?.database ?? '',
        schema: table.externalSchema,
      );
      return;
    }
    final target = TableRef(
      database: widget.tab.tableRef?.database ?? '',
      schema: widget.tab.tableRef?.schema ?? '',
      table: name,
    );
    if (table != null && table.type.isCollection) {
      tabs.openCollection(widget.tab.connectionId, target);
    } else {
      tabs.openTable(widget.tab.connectionId, target);
    }
  }

  CompareSideRef get _scopeSide => CompareSideRef(
    connectionId: widget.tab.connectionId,
    database: widget.tab.tableRef?.database ?? '',
    schema: widget.tab.tableRef?.schema ?? '',
  );

  bool get _canDesign =>
      ref.read(connectionCanDesignDiagramProvider(widget.tab.connectionId));

  Future<void> _tableMenu(DiagramReady ready, String table, Offset at) async {
    final drafted = ready.draft.table(table) != null;
    final external = ready.table(table)?.externalSchema ?? '';
    final design = _canDesign
        ? draftMenuItems(ready, table)
        : const <(String, String)>[];
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(at.dx, at.dy, at.dx, at.dy),
      items: [
        if (!drafted)
          PopupMenuItem(
            key: const Key('diagram-menu-open'),
            value: 'open',
            child: Text(
              external.isEmpty ? 'Open table' : 'Open the $external diagram',
            ),
          ),
        const PopupMenuItem(value: 'hide', child: Text('Hide from diagram')),
        if (design.isNotEmpty) const PopupMenuDivider(),
        for (final (value, label) in design)
          PopupMenuItem(
            key: Key('diagram-menu-$value'),
            value: value,
            child: Text(label),
          ),
      ],
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'open':
        _openTable(ready, table);
      case 'hide':
        ref.read(diagramProvider(widget.tab.id).notifier).hide(table);
      default:
        await draftMenuAction(context, ref, widget.tab.id, table, choice);
    }
  }

  void _newTable() => unawaited(
    newDraftTableFlow(
      context,
      ref,
      widget.tab.id,
      at: _canvas.currentState?.viewCenter,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(diagramProvider(widget.tab.id));
    final controller = ref.read(diagramProvider(widget.tab.id).notifier);
    final tabId = widget.tab.id;
    final canDesign = ref.watch(
      connectionCanDesignDiagramProvider(widget.tab.connectionId),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Toolbar(
          tab: widget.tab,
          state: state,
          scale: _scale,
          onFit: () => _canvas.currentState?.fit(),
          onZoom: (factor) => _canvas.currentState?.zoomBy(factor),
          onRelayout: controller.relayout,
          onRefresh: () => unawaited(controller.load(refresh: true)),
          onShowHidden: controller.showAll,
          onShowInferred: controller.showInferredRelations,
          onSave: () => unawaited(saveDiagramFlow(context, ref, tabId)),
          onExport: (format) =>
              unawaited(exportDiagramFlow(context, ref, tabId, format)),
          canDesign: canDesign,
          onNewTable: _newTable,
          onCompare: ref.watch(compareAvailableProvider)
              ? () => compareWithSide(ref, _scopeSide)
              : null,
          onReview: () => unawaited(reviewDraftFlow(context, ref, tabId)),
          onDiscard: () => unawaited(discardDraftFlow(context, ref, tabId)),
        ),
        const Divider(height: 1),
        Expanded(
          child: switch (state) {
            DiagramLoading() => _Loading(
              state: state,
              onCancel: controller.cancel,
            ),
            DiagramFailed(:final message) => _Message(
              key: const Key('diagram-failed'),
              icon: Icons.error_outline,
              text: message,
              action: 'Retry',
              onAction: () => unawaited(controller.load(refresh: true)),
            ),
            DiagramReady() when state.isEmpty => _Message(
              key: const Key('diagram-empty'),
              icon: Icons.account_tree_outlined,
              text: 'This schema has no tables.',
              action: canDesign ? 'New table' : null,
              onAction: canDesign ? _newTable : null,
              actionKey: 'diagram-empty-new-table',
            ),
            DiagramReady() => DiagramCanvas(
              key: _canvas,
              graph: state.visibleGraph,
              rects: state.visibleRects,
              selected: state.selected,
              fitKey: (state.graph, state.layoutRevision),
              onSelect: controller.select,
              onMoveTable: controller.moveTable,
              onOpenTable: (name) => _openTable(state, name),
              onTableMenu: (name, at) => unawaited(_tableMenu(state, name, at)),
              onScaleChanged: (s) => _scale.value = s,
            ),
          },
        ),
      ],
    );
  }
}

class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.tab,
    required this.state,
    required this.scale,
    required this.onFit,
    required this.onZoom,
    required this.onRelayout,
    required this.onRefresh,
    required this.onShowHidden,
    required this.onShowInferred,
    required this.onSave,
    required this.onExport,
    required this.canDesign,
    required this.onNewTable,
    required this.onCompare,
    required this.onReview,
    required this.onDiscard,
  });

  final EditorTab tab;
  final DiagramState state;
  final ValueNotifier<double> scale;
  final VoidCallback onFit;
  final ValueChanged<double> onZoom;
  final VoidCallback onRelayout;
  final VoidCallback onRefresh;
  final VoidCallback onShowHidden;
  final ValueChanged<bool> onShowInferred;
  final VoidCallback onSave;
  final ValueChanged<ExportFormat> onExport;
  final bool canDesign;
  final VoidCallback onNewTable;
  final VoidCallback? onCompare;
  final VoidCallback onReview;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final current = state;
    final ready = current is DiagramReady ? current : null;
    final shown = ready != null && !ready.isEmpty;
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final file = tab.diagramFile;
    final inferred = ready?.graph.inferredRelationCount ?? 0;
    final external = ready?.graph.externalRelationCount ?? 0;
    return SizedBox(
      height: 40,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            if (ready != null) ...[
              Flexible(
                child: Text(
                  [
                    '${ready.graph.localTableCount} tables',
                    '${ready.graph.relationCount} relations',
                    if (external > 0) '$external to other schemas',
                    if (inferred > 0) '$inferred inferred',
                  ].join(' · '),
                  key: const Key('diagram-summary'),
                  overflow: TextOverflow.ellipsis,
                  style: text.labelLarge,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Text(
                  [
                    if (file != null) diagramNameOf(file),
                    if (ready.dirty) file == null ? 'not saved' : 'changed',
                  ].join(' · '),
                  key: const Key('diagram-saved-state'),
                  overflow: TextOverflow.ellipsis,
                  style: text.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              if (ready.notice != null) ...[
                const SizedBox(width: 12),
                Flexible(
                  child: Text(
                    ready.notice!,
                    key: const Key('diagram-notice'),
                    overflow: TextOverflow.ellipsis,
                    style: text.labelMedium?.copyWith(color: colors.error),
                  ),
                ),
              ],
            ],
            const Spacer(),
            if (ready != null && !ready.draft.isEmpty) ...[
              FilledButton.tonalIcon(
                key: const Key('diagram-review-draft'),
                onPressed: onReview,
                icon: const Icon(Icons.playlist_add_check, size: 18),
                label: Text(
                  'Review ${ready.draft.size} '
                  '${ready.draft.size == 1 ? 'change' : 'changes'}',
                ),
              ),
              IconButton(
                key: const Key('diagram-discard-draft'),
                tooltip: 'Discard the draft',
                icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                onPressed: onDiscard,
              ),
            ],
            if (canDesign)
              IconButton(
                key: const Key('diagram-new-table'),
                tooltip: 'New table ($primaryLabel⌥T)',
                icon: const Icon(Icons.add_box_outlined, size: 18),
                onPressed: ready != null ? onNewTable : null,
              ),
            if (ready != null && inferred > 0)
              TextButton.icon(
                key: const Key('diagram-toggle-inferred'),
                onPressed: () => onShowInferred(!ready.showInferred),
                icon: Icon(
                  ready.showInferred
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 18,
                ),
                label: Text(
                  ready.showInferred ? 'Hide inferred' : 'Show inferred',
                ),
              ),
            if (ready != null && ready.hidden.isNotEmpty)
              TextButton.icon(
                key: const Key('diagram-show-hidden'),
                onPressed: onShowHidden,
                icon: const Icon(Icons.visibility_outlined, size: 18),
                label: Text('Show ${ready.hidden.length} hidden'),
              ),
            IconButton(
              key: const Key('diagram-zoom-out'),
              tooltip: 'Zoom out (−)',
              icon: const Icon(Icons.remove, size: 18),
              onPressed: shown ? () => onZoom(0.8) : null,
            ),
            SizedBox(
              width: 48,
              child: ValueListenableBuilder(
                valueListenable: scale,
                builder: (_, value, _) => Text(
                  shown ? '${(value * 100).round()}%' : '',
                  key: const Key('diagram-zoom'),
                  textAlign: TextAlign.center,
                  style: text.labelMedium,
                ),
              ),
            ),
            IconButton(
              key: const Key('diagram-zoom-in'),
              tooltip: 'Zoom in (+)',
              icon: const Icon(Icons.add, size: 18),
              onPressed: shown ? () => onZoom(1.25) : null,
            ),
            IconButton(
              key: const Key('diagram-fit'),
              tooltip: 'Fit the diagram (0)',
              icon: const Icon(Icons.fit_screen_outlined, size: 18),
              onPressed: shown ? onFit : null,
            ),
            IconButton(
              key: const Key('diagram-relayout'),
              tooltip: 'Arrange automatically',
              icon: const Icon(Icons.auto_awesome_mosaic_outlined, size: 18),
              onPressed: shown ? onRelayout : null,
            ),
            if (onCompare != null)
              IconButton(
                key: const Key('diagram-compare'),
                tooltip: 'Compare with…',
                icon: const Icon(Icons.compare_arrows, size: 18),
                onPressed: onCompare,
              ),
            IconButton(
              key: const Key('diagram-refresh'),
              tooltip: 'Reload from the database',
              icon: const Icon(Icons.refresh, size: 18),
              onPressed: state is DiagramLoading ? null : onRefresh,
            ),
            IconButton(
              key: const Key('diagram-save'),
              tooltip: 'Save diagram to the workspace (${primaryLabel}S)',
              icon: const Icon(Icons.save_outlined, size: 18),
              onPressed: ready != null ? onSave : null,
            ),
            PopupMenuButton<ExportFormat>(
              key: const Key('diagram-export'),
              tooltip: 'Export',
              enabled: shown,
              icon: const Icon(Icons.ios_share, size: 18),
              onSelected: onExport,
              itemBuilder: (_) => [
                PopupMenuItem(
                  key: const Key('diagram-export-svg'),
                  value: ExportFormat.svg,
                  child: Text('Export as SVG ($primaryLabel⇧E)'),
                ),
                PopupMenuItem(
                  key: const Key('diagram-export-png'),
                  value: ExportFormat.png,
                  child: Text('Export as PNG ($primaryLabel⌥⇧E)'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({required this.state, required this.onCancel});

  final DiagramLoading state;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final (progress, label) = _progress(state);
    return Center(
      child: SizedBox(
        width: 280,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(value: progress),
            const SizedBox(height: 12),
            Text(label, key: const Key('diagram-loading')),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('diagram-cancel'),
              onPressed: onCancel,
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}

(double?, String) _progress(DiagramLoading s) => switch (s) {
  _ when s.isSampling && s.collectionsSampled < s.tablesTotal => (
    s.collectionsSampled / s.tablesTotal,
    'Sampling collections ${s.collectionsSampled} / ${s.tablesTotal}',
  ),
  _ when s.isSampling => (null, 'Checking guessed relations…'),
  _ when s.tablesTotal > 0 => (
    s.tablesDone / s.tablesTotal,
    'Loading tables ${s.tablesDone} / ${s.tablesTotal}',
  ),
  _ => (null, 'Loading the schema…'),
};

class _Message extends StatelessWidget {
  const _Message({
    super.key,
    required this.icon,
    required this.text,
    this.action,
    this.onAction,
    this.actionKey = 'diagram-retry',
  });

  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;
  final String actionKey;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 32, color: colors.onSurfaceVariant),
          const SizedBox(height: 8),
          Text(text),
          if (action != null) ...[
            const SizedBox(height: 8),
            FilledButton.tonal(
              key: Key(actionKey),
              onPressed: onAction,
              child: Text(action!),
            ),
          ],
        ],
      ),
    );
  }
}
