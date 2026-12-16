import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../domain/dashboard_models.dart';
import '../../domain/layout_engine.dart';
import 'tile_frame.dart';

class DashboardGridCanvas extends StatefulWidget {
  const DashboardGridCanvas({
    super.key,
    required this.tiles,
    this.tileStates = const {},
    this.previousValues = const {},
    this.accumulatedPoints = const {},
    this.editMode = true,
    this.selectedTileId,
    this.onSelectTile,
    this.onMoveTile,
    this.onResizeTile,
    this.onEditTile,
    this.onRemoveTile,
    this.onRefreshTile,
    this.onCopyTileImage,
    this.canUndo = false,
    this.canRedo = false,
    this.onUndo,
    this.onRedo,
    this.onEditModeChanged,
    this.showToolbar = true,
    this.tilePadding = 6.0,
  });

  final List<DashboardTile> tiles;
  final Map<String, TileRunState> tileStates;
  final Map<String, double?> previousValues;
  final Map<String, List<double?>?> accumulatedPoints;
  final bool editMode;
  final String? selectedTileId;
  final ValueChanged<String?>? onSelectTile;
  final void Function(String tileId, int x, int y)? onMoveTile;
  final void Function(String tileId, int w, int h)? onResizeTile;
  final ValueChanged<DashboardTile>? onEditTile;
  final ValueChanged<String>? onRemoveTile;
  final ValueChanged<String>? onRefreshTile;
  final void Function(String tileId, RenderRepaintBoundary boundary)?
  onCopyTileImage;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final ValueChanged<bool>? onEditModeChanged;
  final bool showToolbar;
  final double tilePadding;

  @override
  State<DashboardGridCanvas> createState() => _DashboardGridCanvasState();
}

class _ActiveInteraction {
  const _ActiveInteraction({
    required this.tileId,
    required this.origin,
    this.delta = Offset.zero,
  });

  final String tileId;
  final TileLayout origin;
  final Offset delta;

  _ActiveInteraction withDelta(Offset nextDelta) =>
      _ActiveInteraction(tileId: tileId, origin: origin, delta: nextDelta);
}

class _DashboardGridCanvasState extends State<DashboardGridCanvas> {
  final Map<String, FocusNode> _focusNodes = {};
  _ActiveInteraction? _drag;
  _ActiveInteraction? _resize;

  @override
  void didUpdateWidget(DashboardGridCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.editMode) {
      _drag = null;
      _resize = null;
    }
    final activeIds = {for (final t in widget.tiles) t.id};
    final staleIds = [
      for (final id in _focusNodes.keys)
        if (!activeIds.contains(id)) id,
    ];
    for (final id in staleIds) {
      _focusNodes.remove(id)?.dispose();
    }
  }

  @override
  void dispose() {
    for (final node in _focusNodes.values) {
      node.dispose();
    }
    _focusNodes.clear();
    super.dispose();
  }

  FocusNode _focusNodeFor(String tileId) => _focusNodes.putIfAbsent(
    tileId,
    () => FocusNode(debugLabel: 'dashboard-tile-$tileId'),
  );

  void _selectAndFocus(String tileId) {
    widget.onSelectTile?.call(tileId);
    _focusNodeFor(tileId).requestFocus();
  }

  KeyEventResult _handleTileKey(DashboardTile tile, KeyEvent event) {
    if (!widget.editMode) return KeyEventResult.ignored;
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final delta = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowLeft => (-1, 0),
      LogicalKeyboardKey.arrowRight => (1, 0),
      LogicalKeyboardKey.arrowUp => (0, -1),
      LogicalKeyboardKey.arrowDown => (0, 1),
      _ => null,
    };
    if (delta == null) return KeyEventResult.ignored;

    final (dx, dy) = delta;
    if (HardwareKeyboard.instance.isShiftPressed) {
      final nextW = (tile.layout.w + dx).clamp(
        LayoutEngine.minWidth,
        LayoutEngine.columns - tile.layout.x,
      );
      final nextH = math.max(LayoutEngine.minHeight, tile.layout.h + dy);
      if (nextW != tile.layout.w || nextH != tile.layout.h) {
        widget.onResizeTile?.call(tile.id, nextW, nextH);
      }
      return KeyEventResult.handled;
    }

    final next = LayoutEngine.clamp(
      tile.layout.copyWith(x: tile.layout.x + dx, y: tile.layout.y + dy),
    );
    if (next.x != tile.layout.x || next.y != tile.layout.y) {
      widget.onMoveTile?.call(tile.id, next.x, next.y);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final hasToolbarControls =
        widget.showToolbar &&
        (widget.editMode ||
            widget.onEditModeChanged != null ||
            widget.onUndo != null ||
            widget.onRedo != null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasToolbarControls)
          _GridToolbar(
            editMode: widget.editMode,
            canUndo: widget.canUndo,
            canRedo: widget.canRedo,
            onUndo: widget.onUndo,
            onRedo: widget.onRedo,
            onEditModeChanged: widget.onEditModeChanged,
          ),
        Expanded(
          child: widget.tiles.isEmpty
              ? const Center(child: Text('No tiles yet'))
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final width = math.max(1.0, constraints.maxWidth);
                    final columnWidth = width / LayoutEngine.columns;
                    return _buildGrid(context, width, columnWidth);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildGrid(
    BuildContext context,
    double canvasWidth,
    double columnWidth,
  ) {
    TileLayout? snapPreview;
    List<DashboardTile> displayTiles = widget.tiles;

    if (_drag != null) {
      final dragged = _drag!;
      final snapped = LayoutEngine.snapMove(
        origin: dragged.origin,
        pixelDelta: dragged.delta,
        columnWidth: columnWidth,
      );
      snapPreview = snapped;
      displayTiles = LayoutEngine.moveTile(
        widget.tiles,
        dragged.tileId,
        x: snapped.x,
        y: snapped.y,
      );
    } else if (_resize != null) {
      final resized = _resize!;
      final snapped = LayoutEngine.snapResize(
        origin: resized.origin,
        pixelDelta: resized.delta,
        columnWidth: columnWidth,
      );
      snapPreview = snapped;
      displayTiles = LayoutEngine.resizeTile(
        widget.tiles,
        resized.tileId,
        w: snapped.w,
        h: snapped.h,
      );
    }

    var rows = LayoutEngine.totalRows(displayTiles);
    if (snapPreview != null && snapPreview.bottom > rows) {
      rows = snapPreview.bottom;
    }
    final canvasHeight = math.max(1, rows) * LayoutEngine.rowHeight;

    return SingleChildScrollView(
      child: SizedBox(
        width: canvasWidth,
        height: canvasHeight,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            for (final tile in displayTiles)
              _buildPositionedTile(
                tile: tile,
                columnWidth: columnWidth,
                canvasWidth: canvasWidth,
              ),
            if (snapPreview != null)
              _SnapPreviewBox(
                layout: snapPreview,
                columnWidth: columnWidth,
                tilePadding: widget.tilePadding,
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildPositionedTile({
    required DashboardTile tile,
    required double columnWidth,
    required double canvasWidth,
  }) {
    final isDragging = _drag?.tileId == tile.id;
    final isResizing = _resize?.tileId == tile.id;

    double left = tile.layout.x * columnWidth;
    double top = tile.layout.y * LayoutEngine.rowHeight;
    double width = tile.layout.w * columnWidth;
    double height = tile.layout.h * LayoutEngine.rowHeight;

    if (isDragging && _drag != null) {
      final origin = _drag!.origin;
      final delta = _drag!.delta;
      width = origin.w * columnWidth;
      height = origin.h * LayoutEngine.rowHeight;
      left = (origin.x * columnWidth + delta.dx).clamp(
        0.0,
        math.max(0.0, canvasWidth - width),
      );
      top = math.max(0.0, origin.y * LayoutEngine.rowHeight + delta.dy);
    } else if (isResizing && _resize != null) {
      final origin = _resize!.origin;
      final delta = _resize!.delta;
      left = origin.x * columnWidth;
      top = origin.y * LayoutEngine.rowHeight;
      final minW = LayoutEngine.minWidth * columnWidth;
      final maxW = (LayoutEngine.columns - origin.x) * columnWidth;
      final minH = LayoutEngine.minHeight * LayoutEngine.rowHeight;
      width = (origin.w * columnWidth + delta.dx).clamp(minW, maxW);
      height = math.max(minH, origin.h * LayoutEngine.rowHeight + delta.dy);
    }

    return Positioned(
      key: Key('grid-tile-${tile.id}'),
      left: left,
      top: top,
      width: width,
      height: height,
      child: Padding(
        padding: EdgeInsets.all(widget.tilePadding),
        child: Focus(
          key: Key('tile-focus-${tile.id}'),
          focusNode: _focusNodeFor(tile.id),
          onKeyEvent: (_, event) => _handleTileKey(tile, event),
          child: TileFrame(
            tile: tile,
            runState: widget.tileStates[tile.id],
            previousValue: widget.previousValues[tile.id],
            accumulatedPoints: widget.accumulatedPoints[tile.id],
            editMode: widget.editMode,
            selected: widget.selectedTileId == tile.id,
            isDragging: isDragging,
            isResizing: isResizing,
            onSelect: () => _selectAndFocus(tile.id),
            onRefresh: widget.onRefreshTile != null
                ? () => widget.onRefreshTile!(tile.id)
                : null,
            onEdit: widget.onEditTile != null
                ? () => widget.onEditTile!(tile)
                : null,
            onRemove: widget.onRemoveTile != null
                ? () => widget.onRemoveTile!(tile.id)
                : null,
            onCopyImage: widget.onCopyTileImage != null
                ? (boundary) => widget.onCopyTileImage!(tile.id, boundary)
                : null,
            onMoveStart: widget.editMode
                ? (_) {
                    _selectAndFocus(tile.id);
                    setState(() {
                      _resize = null;
                      _drag = _ActiveInteraction(
                        tileId: tile.id,
                        origin: tile.layout,
                      );
                    });
                  }
                : null,
            onMoveUpdate: widget.editMode
                ? (details) {
                    if (_drag?.tileId != tile.id) return;
                    setState(() {
                      _drag = _drag!.withDelta(_drag!.delta + details.delta);
                    });
                  }
                : null,
            onMoveEnd: widget.editMode ? (_) => _finishDrag(columnWidth) : null,
            onMoveCancel: widget.editMode ? _cancelInteraction : null,
            onResizeStart: widget.editMode
                ? (_) {
                    _selectAndFocus(tile.id);
                    setState(() {
                      _drag = null;
                      _resize = _ActiveInteraction(
                        tileId: tile.id,
                        origin: tile.layout,
                      );
                    });
                  }
                : null,
            onResizeUpdate: widget.editMode
                ? (details) {
                    if (_resize?.tileId != tile.id) return;
                    setState(() {
                      _resize = _resize!.withDelta(
                        _resize!.delta + details.delta,
                      );
                    });
                  }
                : null,
            onResizeEnd: widget.editMode
                ? (_) => _finishResize(columnWidth)
                : null,
            onResizeCancel: widget.editMode ? _cancelInteraction : null,
          ),
        ),
      ),
    );
  }

  void _finishDrag(double columnWidth) {
    final active = _drag;
    setState(() => _drag = null);
    if (active == null) return;
    final snapped = LayoutEngine.snapMove(
      origin: active.origin,
      pixelDelta: active.delta,
      columnWidth: columnWidth,
    );
    if (snapped.x != active.origin.x || snapped.y != active.origin.y) {
      widget.onMoveTile?.call(active.tileId, snapped.x, snapped.y);
    }
  }

  void _finishResize(double columnWidth) {
    final active = _resize;
    setState(() => _resize = null);
    if (active == null) return;
    final snapped = LayoutEngine.snapResize(
      origin: active.origin,
      pixelDelta: active.delta,
      columnWidth: columnWidth,
    );
    if (snapped.w != active.origin.w || snapped.h != active.origin.h) {
      widget.onResizeTile?.call(active.tileId, snapped.w, snapped.h);
    }
  }

  void _cancelInteraction() {
    if (_drag == null && _resize == null) return;
    setState(() {
      _drag = null;
      _resize = null;
    });
  }
}

class _GridToolbar extends StatelessWidget {
  const _GridToolbar({
    required this.editMode,
    required this.canUndo,
    required this.canRedo,
    this.onUndo,
    this.onRedo,
    this.onEditModeChanged,
  });

  final bool editMode;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final ValueChanged<bool>? onEditModeChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Row(
        children: [
          if (editMode) ...[
            IconButton(
              key: const Key('grid-undo-button'),
              icon: const Icon(Icons.undo, size: 18),
              tooltip: 'Undo layout',
              onPressed: canUndo ? onUndo : null,
            ),
            IconButton(
              key: const Key('grid-redo-button'),
              icon: const Icon(Icons.redo, size: 18),
              tooltip: 'Redo layout',
              onPressed: canRedo ? onRedo : null,
            ),
          ],
          const Spacer(),
          if (onEditModeChanged != null)
            TextButton.icon(
              key: const Key('grid-edit-mode-toggle'),
              icon: Icon(
                editMode ? Icons.visibility_outlined : Icons.edit_outlined,
                size: 16,
              ),
              label: Text(editMode ? 'View mode' : 'Edit layout'),
              onPressed: () => onEditModeChanged!(!editMode),
            ),
        ],
      ),
    );
  }
}

class _SnapPreviewBox extends StatelessWidget {
  const _SnapPreviewBox({
    required this.layout,
    required this.columnWidth,
    required this.tilePadding,
  });

  final TileLayout layout;
  final double columnWidth;
  final double tilePadding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Positioned(
      key: const Key('grid-snap-preview'),
      left: layout.x * columnWidth,
      top: layout.y * LayoutEngine.rowHeight,
      width: layout.w * columnWidth,
      height: layout.h * LayoutEngine.rowHeight,
      child: IgnorePointer(
        child: Padding(
          padding: EdgeInsets.all(tilePadding),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: scheme.primary, width: 2),
            ),
          ),
        ),
      ),
    );
  }
}
