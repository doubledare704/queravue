import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';

import '../../../../core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import '../../domain/dashboard_models.dart';
import '../charts/dashboard_chart.dart';
import '../../../../shared/theme.dart';

class TileFrame extends StatefulWidget {
  const TileFrame({
    super.key,
    required this.tile,
    this.runState,
    this.previousValue,
    this.accumulatedPoints,
    this.editMode = true,
    this.selected = false,
    this.isDragging = false,
    this.isResizing = false,
    this.onSelect,
    this.onRefresh,
    this.onEdit,
    this.onRemove,
    this.onCopyImage,
    this.onMoveStart,
    this.onMoveUpdate,
    this.onMoveEnd,
    this.onMoveCancel,
    this.onResizeStart,
    this.onResizeUpdate,
    this.onResizeEnd,
    this.onResizeCancel,
  });

  final DashboardTile tile;
  final TileRunState? runState;
  final double? previousValue;
  final List<double?>? accumulatedPoints;
  final bool editMode;
  final bool selected;
  final bool isDragging;
  final bool isResizing;
  final VoidCallback? onSelect;
  final VoidCallback? onRefresh;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;
  final ValueChanged<RenderRepaintBoundary>? onCopyImage;
  final GestureDragStartCallback? onMoveStart;
  final GestureDragUpdateCallback? onMoveUpdate;
  final GestureDragEndCallback? onMoveEnd;
  final GestureDragCancelCallback? onMoveCancel;
  final GestureDragStartCallback? onResizeStart;
  final GestureDragUpdateCallback? onResizeUpdate;
  final GestureDragEndCallback? onResizeEnd;
  final GestureDragCancelCallback? onResizeCancel;

  @override
  State<TileFrame> createState() => _TileFrameState();
}

class _TileFrameState extends State<TileFrame> {
  final _chartBoundary = GlobalKey();

  void _copyChartImage() => widget.onCopyImage!(
    _chartBoundary.currentContext!.findRenderObject()! as RenderRepaintBoundary,
  );

  @override
  Widget build(BuildContext context) {
    final TileFrame(
      :tile,
      :runState,
      :previousValue,
      :accumulatedPoints,
      :editMode,
      :selected,
      :isDragging,
      :isResizing,
      :onSelect,
      :onRefresh,
      :onEdit,
      :onRemove,
      :onCopyImage,
      :onMoveStart,
      :onMoveUpdate,
      :onMoveEnd,
      :onMoveCancel,
      :onResizeStart,
      :onResizeUpdate,
      :onResizeEnd,
      :onResizeCancel,
    ) = widget;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final activeBorder = selected || isDragging || isResizing;
    final borderColor = activeBorder ? scheme.primary : scheme.outlineVariant;
    final borderWidth = activeBorder ? 2.0 : 1.0;
    final titleText = tile.title.trim().isEmpty ? 'Untitled tile' : tile.title;
    final isRunning = runState?.isRunning ?? false;
    final protoError = runState?.error != null
        ? _toProtoError(runState!.error!)
        : null;

    return RepaintBoundary(
      key: Key('tile-repaint-${tile.id}'),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: onSelect,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor, width: borderWidth),
            boxShadow: isDragging || isResizing
                ? [
                    BoxShadow(
                      color: scheme.shadow.withValues(alpha: 0.16),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(7),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _TileHeader(
                      tileId: tile.id,
                      title: titleText,
                      editMode: editMode,
                      isDragging: isDragging,
                      isRunning: isRunning,
                      onRefresh: onRefresh,
                      onEdit: onEdit,
                      onRemove: onRemove,
                      onCopyImage: onCopyImage == null ? null : _copyChartImage,
                      onMoveStart: onMoveStart,
                      onMoveUpdate: onMoveUpdate,
                      onMoveEnd: onMoveEnd,
                      onMoveCancel: onMoveCancel,
                    ),
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: scheme.outlineVariant,
                    ),
                    Expanded(
                      child: RepaintBoundary(
                        key: _chartBoundary,
                        child: ColoredBox(
                          color: scheme.surfaceContainerLow,
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: DashboardChart(
                              title: titleText,
                              data: runState?.data,
                              spec: tile.chart.toProto(),
                              error: protoError,
                              previousValue: previousValue,
                              accumulatedPoints: accumulatedPoints,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (editMode)
                  PositionedDirectional(
                    end: 2,
                    bottom: 2,
                    child: _ResizeHandle(
                      tileId: tile.id,
                      title: titleText,
                      onResizeStart: onResizeStart,
                      onResizeUpdate: onResizeUpdate,
                      onResizeEnd: onResizeEnd,
                      onResizeCancel: onResizeCancel,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TileHeader extends StatelessWidget {
  const _TileHeader({
    required this.tileId,
    required this.title,
    required this.editMode,
    required this.isDragging,
    required this.isRunning,
    this.onRefresh,
    this.onEdit,
    this.onRemove,
    this.onCopyImage,
    this.onMoveStart,
    this.onMoveUpdate,
    this.onMoveEnd,
    this.onMoveCancel,
  });

  final String tileId;
  final String title;
  final bool editMode;
  final bool isDragging;
  final bool isRunning;
  final VoidCallback? onRefresh;
  final VoidCallback? onEdit;
  final VoidCallback? onRemove;
  final VoidCallback? onCopyImage;
  final GestureDragStartCallback? onMoveStart;
  final GestureDragUpdateCallback? onMoveUpdate;
  final GestureDragEndCallback? onMoveEnd;
  final GestureDragCancelCallback? onMoveCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final titleWidget = Expanded(
      child: Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
    );

    final headerContent = Row(
      children: [
        if (editMode) ...[
          Icon(Icons.drag_indicator, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: 4),
        ],
        titleWidget,
        if (isRunning) ...[
          const SizedBox(width: 6),
          const SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ],
      ],
    );

    return Container(
      height: scaledExtent(context, 34),
      padding: const EdgeInsetsDirectional.only(start: 8, end: 4),
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
      child: Row(
        children: [
          Expanded(
            child: editMode
                ? Semantics(
                    label: 'Move $title',
                    child: MouseRegion(
                      cursor: isDragging
                          ? SystemMouseCursors.grabbing
                          : SystemMouseCursors.grab,
                      child: GestureDetector(
                        key: Key('tile-drag-handle-$tileId'),
                        behavior: HitTestBehavior.opaque,
                        onPanStart: onMoveStart,
                        onPanUpdate: onMoveUpdate,
                        onPanEnd: onMoveEnd,
                        onPanCancel: onMoveCancel,
                        child: SizedBox(
                          height: scaledExtent(context, 34),
                          child: headerContent,
                        ),
                      ),
                    ),
                  )
                : headerContent,
          ),
          if (onRefresh != null)
            _HeaderIconButton(
              key: Key('tile-refresh-button-$tileId'),
              icon: Icons.refresh,
              tooltip: 'Refresh tile',
              onPressed: onRefresh!,
            ),
          if (onCopyImage != null)
            _HeaderIconButton(
              key: Key('tile-copy-image-button-$tileId'),
              icon: Icons.image_outlined,
              tooltip: 'Copy as PNG',
              onPressed: onCopyImage!,
            ),
          if (editMode && onEdit != null)
            _HeaderIconButton(
              key: Key('tile-edit-button-$tileId'),
              icon: Icons.edit_outlined,
              tooltip: 'Edit tile',
              onPressed: onEdit!,
            ),
          if (editMode && onRemove != null)
            _HeaderIconButton(
              key: Key('tile-remove-button-$tileId'),
              icon: Icons.close,
              tooltip: 'Remove tile',
              onPressed: onRemove!,
            ),
        ],
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  const _HeaderIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: Icon(icon, size: 16),
    tooltip: tooltip,
    onPressed: onPressed,
    padding: EdgeInsets.zero,
    constraints: const BoxConstraints.tightFor(width: 26, height: 26),
    visualDensity: VisualDensity.compact,
  );
}

class _ResizeHandle extends StatelessWidget {
  const _ResizeHandle({
    required this.tileId,
    required this.title,
    this.onResizeStart,
    this.onResizeUpdate,
    this.onResizeEnd,
    this.onResizeCancel,
  });

  final String tileId;
  final String title;
  final GestureDragStartCallback? onResizeStart;
  final GestureDragUpdateCallback? onResizeUpdate;
  final GestureDragEndCallback? onResizeEnd;
  final GestureDragCancelCallback? onResizeCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Resize $title',
      child: MouseRegion(
        cursor: SystemMouseCursors.resizeUpLeftDownRight,
        child: GestureDetector(
          key: Key('tile-resize-handle-$tileId'),
          behavior: HitTestBehavior.opaque,
          onPanStart: onResizeStart,
          onPanUpdate: onResizeUpdate,
          onPanEnd: onResizeEnd,
          onPanCancel: onResizeCancel,
          child: SizedBox(
            width: 20,
            height: 20,
            child: CustomPaint(
              painter: _ResizeGripPainter(color: scheme.onSurfaceVariant),
            ),
          ),
        ),
      ),
    );
  }
}

class _ResizeGripPainter extends CustomPainter {
  const _ResizeGripPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.7)
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(size.width - 11, size.height - 3),
      Offset(size.width - 3, size.height - 11),
      paint,
    );
    canvas.drawLine(
      Offset(size.width - 7, size.height - 3),
      Offset(size.width - 3, size.height - 7),
      paint,
    );
  }

  @override
  bool shouldRepaint(_ResizeGripPainter oldDelegate) =>
      oldDelegate.color != color;
}

pb.DashboardError _toProtoError(DashboardFailure failure) => pb.DashboardError(
  kind: switch (failure.kind) {
    DashboardErrorKind.notReadOnly =>
      pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_NOT_READ_ONLY,
    DashboardErrorKind.tooLarge =>
      pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_TOO_LARGE,
    DashboardErrorKind.conflict =>
      pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_CONFLICT,
    DashboardErrorKind.unsupportedEngine =>
      pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE,
    DashboardErrorKind.connectionNotFound =>
      pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_CONNECTION_NOT_FOUND,
    DashboardErrorKind.unsupportedVersion =>
      pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_UNSUPPORTED_VERSION,
    DashboardErrorKind.invalid =>
      pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_INVALID,
    DashboardErrorKind.notFound =>
      pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_NOT_FOUND,
    DashboardErrorKind.timeout =>
      pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_TIMEOUT,
    DashboardErrorKind.queryFailed =>
      pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_QUERY_FAILED,
    DashboardErrorKind.readOnlyUnavailable =>
      pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_READ_ONLY_UNAVAILABLE,
    DashboardErrorKind.unspecified =>
      pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_UNSPECIFIED,
  },
  message: failure.message,
  hint: failure.hint,
  currentHash: failure.currentHash,
);
