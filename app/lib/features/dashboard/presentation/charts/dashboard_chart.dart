import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;

import 'chart_format.dart';
import 'chart_geometry.dart';
import 'chart_painters.dart';
import 'chart_series.dart';
import 'kpi_tile.dart';
import 'label_cache.dart';
import 'legend.dart';
import 'palette.dart';
import 'pie_chart.dart';
import 'table_tile.dart';

/// Treat data and spec as immutable snapshots. Pass new instances on refresh.
class DashboardChart extends StatefulWidget {
  const DashboardChart({
    super.key,
    required this.title,
    this.data,
    required this.spec,
    this.error,
    this.previousValue,
    this.accumulatedPoints,
  });

  final String title;
  final pb.ChartData? data;
  final pb.ChartSpec spec;
  final pb.DashboardError? error;
  final double? previousValue;
  final List<double?>? accumulatedPoints;

  @override
  State<DashboardChart> createState() => _DashboardChartState();
}

class _DashboardChartState extends State<DashboardChart> {
  final _hover = ValueNotifier<Offset?>(null);
  final _labels = LabelCache();
  final _toggleFocus = FocusNode(debugLabel: 'chart-table-toggle');
  final _toggleKey = GlobalKey();
  ChartGeometry? _geometry;
  ChartSeriesData? _series;
  PieChartData? _pieData;
  KpiData? _kpiData;
  TableTileData? _tableData;
  TableTileData? _rawTableData;
  bool _showAsTable = false;
  int? _debugInputHash;

  @override
  void didUpdateWidget(DashboardChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.data, oldWidget.data) ||
        widget.spec != oldWidget.spec) {
      _geometry = null;
      _series = null;
      _pieData = null;
      _kpiData = null;
      _tableData = null;
      _rawTableData = null;
      if (widget.spec.hasTable()) {
        _showAsTable = false;
      }
    } else if (widget.previousValue != oldWidget.previousValue ||
        !listEquals(widget.accumulatedPoints, oldWidget.accumulatedPoints)) {
      _kpiData = null;
    }
  }

  @override
  void dispose() {
    _hover.dispose();
    _labels.dispose();
    _toggleFocus.dispose();
    super.dispose();
  }

  void _toggleTable() {
    setState(() {
      _showAsTable = !_showAsTable;
      _hover.value = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = Palette(theme.colorScheme);
    final scheme = colors.scheme;
    final spec = widget.spec;
    final data = widget.data;
    final error = widget.error;

    if (data == null) {
      if (error != null) {
        return _singleNodeTile(
          summary: '${widget.title}. ${_errorSummary(error)}',
          child: _ChartErrorView(error: error, scheme: scheme, theme: theme),
        );
      }
      return _singleNodeTile(
        summary: '${widget.title}. No data yet',
        child: _ChartMessageView(
          icon: Icons.query_stats_outlined,
          message: 'No data yet',
          scheme: scheme,
          theme: theme,
        ),
      );
    }

    if (spec.whichKind() == pb.ChartSpec_Kind.notSet) {
      return _singleNodeTile(
        summary: '${widget.title}. No chart configuration',
        child: _ChartMessageView(
          icon: Icons.bar_chart_outlined,
          message: 'No chart configuration.',
          scheme: scheme,
          theme: theme,
        ),
      );
    }

    assert(() {
      final hash = Object.hash(data, spec);
      assert(
        (_series == null &&
                _pieData == null &&
                _kpiData == null &&
                _tableData == null) ||
            _debugInputHash == hash,
        'DashboardChart inputs changed in place. Pass new data and spec snapshots.',
      );
      _debugInputHash = hash;
      return true;
    }());

    if (data.columns.isEmpty && data.rows.isEmpty) {
      final emptyDetail = 'Empty, 0 rows${data.truncated ? ', truncated' : ''}';
      final emptySummary = '${widget.title}. $emptyDetail';
      final emptyView = _ChartMessageView(
        icon: Icons.inbox_outlined,
        message: 'No rows',
        scheme: scheme,
        theme: theme,
      );
      if (error != null) {
        return RepaintBoundary(
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            child: _StaleErrorOverlay(
              error: error,
              scheme: scheme,
              theme: theme,
              child: Semantics(
                container: true,
                excludeSemantics: true,
                label: '${widget.title}. ${_errorSummary(error)}. $emptyDetail',
                child: emptyView,
              ),
            ),
          ),
        );
      }
      return _singleNodeTile(summary: emptySummary, child: emptyView);
    }

    final resolved = _resolveContent(data, spec, colors, theme);
    final canToggleTable =
        !spec.hasTable() && (data.rows.isNotEmpty || resolved.hasMappingError);

    if (error != null && resolved.hasMappingError) {
      return _singleNodeTile(
        summary: '${widget.title}. ${_errorSummary(error)}',
        child: _ChartErrorView(error: error, scheme: scheme, theme: theme),
      );
    }

    final Widget body;
    final String summary;
    final bool isTableView;
    Widget? toggleButton;

    if (canToggleTable && _showAsTable) {
      final rawTable = _rawTableData ??= TableTileData.fromProto(data);
      final baseSummary = resolved.hasMappingError
          ? rawTable.summary
          : resolved.summary;
      summary = '${widget.title}. $baseSummary, showing as table';
      isTableView = true;
      toggleButton = FocusTraversalOrder(
        order: const NumericFocusOrder(0),
        child: _TableViewToggleButton(
          key: _toggleKey,
          tileTitle: widget.title,
          active: true,
          scheme: scheme,
          focusNode: _toggleFocus,
          onPressed: _toggleTable,
        ),
      );
      final tableView = TableTile(tableData: rawTable);
      if (error != null) {
        body = tableView;
      } else {
        return RepaintBoundary(
          child: FocusTraversalGroup(
            policy: OrderedTraversalPolicy(),
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TableViewHeaderBar(
                    scheme: scheme,
                    theme: theme,
                    toggleButton: toggleButton,
                  ),
                  Expanded(
                    child: Semantics(
                      container: true,
                      explicitChildNodes: true,
                      label: summary,
                      child: FocusTraversalOrder(
                        order: const NumericFocusOrder(1),
                        child: tableView,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }
    } else {
      summary = '${widget.title}. ${resolved.summary}';
      isTableView = spec.hasTable() && !resolved.hasMappingError;
      if (canToggleTable) {
        toggleButton = FocusTraversalOrder(
          order: const NumericFocusOrder(0),
          child: _TableViewToggleButton(
            key: _toggleKey,
            tileTitle: widget.title,
            active: false,
            scheme: scheme,
            focusNode: _toggleFocus,
            onPressed: _toggleTable,
          ),
        );
      }
      final showTruncationChip =
          !resolved.hasMappingError &&
          !spec.hasTable() &&
          data.truncated &&
          data.rows.isNotEmpty;
      body = showTruncationChip
          ? Stack(
              fit: StackFit.expand,
              children: [
                resolved.child,
                PositionedDirectional(
                  start: spec.hasLine() || spec.hasBar() ? null : 10,
                  end: spec.hasLine() || spec.hasBar() ? 22 : null,
                  top: spec.hasLine() || spec.hasBar() ? 34 : null,
                  bottom: spec.hasLine() || spec.hasBar() ? null : 4,
                  child: IgnorePointer(
                    child: _TruncationChip(
                      rowCount: data.rows.length,
                      scheme: scheme,
                      theme: theme,
                    ),
                  ),
                ),
              ],
            )
          : resolved.child;
    }

    if (error != null) {
      return RepaintBoundary(
        child: FocusTraversalGroup(
          policy: OrderedTraversalPolicy(),
          child: Semantics(
            container: true,
            explicitChildNodes: true,
            child: _StaleErrorOverlay(
              error: error,
              scheme: scheme,
              theme: theme,
              trailing: toggleButton,
              child: Semantics(
                container: true,
                explicitChildNodes: isTableView,
                excludeSemantics: !isTableView,
                label: '$summary. ${_errorSummary(error)}',
                child: FocusTraversalOrder(
                  order: const NumericFocusOrder(1),
                  child: body,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return RepaintBoundary(
      child: FocusTraversalGroup(
        policy: OrderedTraversalPolicy(),
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Semantics(
                container: true,
                explicitChildNodes: isTableView,
                excludeSemantics: !isTableView,
                sortKey: const OrdinalSortKey(1),
                label: summary,
                child: FocusTraversalOrder(
                  order: const NumericFocusOrder(1),
                  child: body,
                ),
              ),
              if (toggleButton != null)
                PositionedDirectional(
                  top: 0,
                  end: 0,
                  child: Semantics(
                    sortKey: const OrdinalSortKey(0),
                    child: toggleButton,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _singleNodeTile({required String summary, required Widget child}) =>
      RepaintBoundary(
        child: Semantics(
          container: true,
          excludeSemantics: true,
          label: summary,
          child: child,
        ),
      );

  ({Widget child, String summary, bool hasMappingError}) _resolveContent(
    pb.ChartData data,
    pb.ChartSpec spec,
    Palette colors,
    ThemeData theme,
  ) {
    final scheme = colors.scheme;
    try {
      switch (spec.whichKind()) {
        case pb.ChartSpec_Kind.line:
          final series = _series ??= ChartSeriesData.line(data, spec.line);
          return _seriesOrEmpty(data, series, colors, theme);
        case pb.ChartSpec_Kind.bar:
          final series = _series ??= ChartSeriesData.bar(data, spec.bar);
          return _seriesOrEmpty(data, series, colors, theme);
        case pb.ChartSpec_Kind.pie:
          final pie = _pieData ??= PieChartData.fromProto(data, spec.pie);
          if (data.rows.isEmpty) {
            return _emptyResult(data, scheme, theme);
          }
          return (
            child: PieChartView(data: pie, colors: colors, labels: _labels),
            summary: pie.summary,
            hasMappingError: false,
          );
        case pb.ChartSpec_Kind.kpi:
          final kpi = _kpiData ??= KpiData.fromProto(
            data,
            spec.kpi,
            previousValue: widget.previousValue,
            accumulatedPoints: widget.accumulatedPoints,
          );
          if (data.rows.isEmpty) {
            return _emptyResult(data, scheme, theme);
          }
          return (
            child: KpiTile(data: kpi, colors: colors),
            summary: kpi.summary,
            hasMappingError: false,
          );
        case pb.ChartSpec_Kind.table:
          final table = _tableData ??= TableTileData.fromProto(
            data,
            columnsFilter: spec.table.columns,
          );
          return (
            child: TableTile(tableData: table),
            summary: table.summary,
            hasMappingError: false,
          );
        case pb.ChartSpec_Kind.notSet:
          return (
            child: _ChartMessageView(
              icon: Icons.bar_chart_outlined,
              message: 'No chart configuration.',
              scheme: scheme,
              theme: theme,
            ),
            summary: 'No chart configuration',
            hasMappingError: true,
          );
      }
    } on ChartMappingError catch (error) {
      return (
        child: _ChartMessageView(
          icon: Icons.warning_amber_rounded,
          message: error.message,
          scheme: scheme,
          theme: theme,
          isError: true,
        ),
        summary: error.message,
        hasMappingError: true,
      );
    }
  }

  ({Widget child, String summary, bool hasMappingError}) _emptyResult(
    pb.ChartData data,
    ColorScheme scheme,
    ThemeData theme,
  ) => (
    child: _ChartMessageView(
      icon: Icons.inbox_outlined,
      message: 'No rows',
      scheme: scheme,
      theme: theme,
    ),
    summary: 'Empty, 0 rows${data.truncated ? ', truncated' : ''}',
    hasMappingError: false,
  );

  ({Widget child, String summary, bool hasMappingError}) _seriesOrEmpty(
    pb.ChartData data,
    ChartSeriesData series,
    Palette colors,
    ThemeData theme,
  ) {
    if (data.rows.isEmpty) {
      return _emptyResult(data, colors.scheme, theme);
    }
    return (
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          if (_geometry?.size != size || !identical(_geometry?.data, series)) {
            _geometry = ChartGeometry(series, size);
          }
          final g = _geometry!;
          return MouseRegion(
            onHover: (e) => _hover.value = e.localPosition,
            onExit: (_) => _hover.value = null,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  child: CustomPaint(
                    isComplex: true,
                    painter: SeriesPainter(g, colors, _labels),
                  ),
                ),
                if (!g.plot.isEmpty && series.series.isNotEmpty)
                  Positioned(
                    left: g.plot.left,
                    top: 0,
                    width: math.max(0.0, g.plot.width - 18),
                    height: 30,
                    child: Legend(
                      series: series.series,
                      colors: colors,
                      labels: _labels,
                    ),
                  ),
                CustomPaint(painter: HoverPainter(g, colors, _labels, _hover)),
              ],
            ),
          );
        },
      ),
      summary: series.summary,
      hasMappingError: false,
    );
  }
}

class _TableViewHeaderBar extends StatelessWidget {
  const _TableViewHeaderBar({
    required this.scheme,
    required this.theme,
    required this.toggleButton,
  });

  final ColorScheme scheme;
  final ThemeData theme;
  final Widget toggleButton;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 32),
    child: Container(
      padding: const EdgeInsetsDirectional.only(start: 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        border: Border(
          bottom: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: ExcludeSemantics(
              child: Text(
                'Table view',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    (theme.textTheme.labelSmall ??
                            const TextStyle(fontSize: 11))
                        .copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ),
          toggleButton,
        ],
      ),
    ),
  );
}

/// True while a tile is rendered to an image, so chrome stays out of it.
final tileImageCapture = ValueNotifier<bool>(false);

class _TableViewToggleButton extends StatefulWidget {
  const _TableViewToggleButton({
    super.key,
    required this.tileTitle,
    required this.active,
    required this.scheme,
    required this.focusNode,
    required this.onPressed,
  });

  final String tileTitle;
  final bool active;
  final ColorScheme scheme;
  final FocusNode focusNode;
  final VoidCallback onPressed;

  @override
  State<_TableViewToggleButton> createState() => _TableViewToggleButtonState();
}

class _TableViewToggleButtonState extends State<_TableViewToggleButton> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final tooltip = widget.active ? 'Show as chart' : 'Show as table';
    final focusActive =
        _focused ||
        (widget.focusNode.hasFocus &&
            FocusManager.instance.highlightMode ==
                FocusHighlightMode.traditional);
    final fg = widget.active
        ? widget.scheme.primary
        : widget.scheme.onSurfaceVariant;
    final bg = widget.active
        ? widget.scheme.primaryContainer.withValues(alpha: 0.55)
        : (_hovered || focusActive)
        ? widget.scheme.surfaceContainerHighest
        : Colors.transparent;

    Widget button = MergeSemantics(
      child: Semantics(
        button: true,
        toggled: widget.active,
        label: 'Show as table',
        hint: 'Switches ${widget.tileTitle} between chart and table view',
        child: FocusableActionDetector(
          focusNode: widget.focusNode,
          onShowHoverHighlight: (v) => setState(() => _hovered = v),
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          mouseCursor: SystemMouseCursors.click,
          shortcuts: const {
            SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
            SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
          },
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onPressed();
                return null;
              },
            ),
          },
          child: GestureDetector(
            onTap: widget.onPressed,
            behavior: HitTestBehavior.opaque,
            child: SizedBox(
              width: 32,
              height: 32,
              child: Center(
                child: Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(5),
                    border: focusActive
                        ? Border.all(color: widget.scheme.primary, width: 1.5)
                        : null,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    widget.active
                        ? Icons.insert_chart_outlined
                        : Icons.table_chart_outlined,
                    size: 15,
                    color: fg,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    if (Overlay.maybeOf(context) != null &&
        Localizations.of<MaterialLocalizations>(
              context,
              MaterialLocalizations,
            ) !=
            null) {
      button = Tooltip(
        message: tooltip,
        excludeFromSemantics: true,
        child: button,
      );
    }
    return ValueListenableBuilder<bool>(
      valueListenable: tileImageCapture,
      builder: (_, capturing, child) =>
          Opacity(opacity: capturing ? 0 : 1, child: child),
      child: button,
    );
  }
}

class _TruncationChip extends StatelessWidget {
  const _TruncationChip({
    required this.rowCount,
    required this.scheme,
    required this.theme,
  });

  final int rowCount;
  final ColorScheme scheme;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: scheme.surfaceContainerHigh.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(4),
      border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.7)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.info_outline, size: 11, color: scheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            'Showing first ${ChartFormat.number(rowCount)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: (theme.textTheme.labelSmall ?? const TextStyle(fontSize: 10))
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    ),
  );
}

class _ChartMessageView extends StatelessWidget {
  const _ChartMessageView({
    required this.icon,
    required this.message,
    required this.scheme,
    required this.theme,
    this.isError = false,
  });

  final IconData icon;
  final String message;
  final ColorScheme scheme;
  final ThemeData theme;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final fg = isError ? scheme.error : scheme.onSurfaceVariant;
    return Center(
      child: SingleChildScrollView(
        primary: false,
        padding: const EdgeInsetsDirectional.fromSTEB(20, 24, 36, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: fg),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style:
                  (theme.textTheme.bodySmall ?? const TextStyle(fontSize: 12))
                      .copyWith(color: isError ? scheme.onSurface : fg),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChartErrorView extends StatelessWidget {
  const _ChartErrorView({
    required this.error,
    required this.scheme,
    required this.theme,
  });

  final pb.DashboardError error;
  final ColorScheme scheme;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final title = _errorTitle(error.kind);
    final detail = error.message.isNotEmpty ? error.message : title;
    final fg = scheme.onErrorContainer;

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Center(
        child: SingleChildScrollView(
          primary: false,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.errorContainer.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: scheme.error.withValues(alpha: 0.35)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(_errorIcon(error.kind), size: 16, color: fg),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        title,
                        style:
                            (theme.textTheme.labelMedium ??
                                    const TextStyle(fontSize: 12))
                                .copyWith(
                                  color: fg,
                                  fontWeight: FontWeight.w600,
                                ),
                      ),
                    ),
                  ],
                ),
                if (error.message.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    detail,
                    style:
                        (theme.textTheme.bodySmall ??
                                const TextStyle(fontSize: 12))
                            .copyWith(color: fg),
                  ),
                ],
                if (error.hint.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surface.withValues(alpha: 0.7),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      error.hint,
                      style:
                          (theme.textTheme.bodySmall ??
                                  const TextStyle(fontSize: 11))
                              .copyWith(color: scheme.onSurface),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StaleErrorOverlay extends StatelessWidget {
  const _StaleErrorOverlay({
    required this.error,
    required this.scheme,
    required this.theme,
    required this.child,
    this.trailing,
  });

  final pb.DashboardError error;
  final ColorScheme scheme;
  final ThemeData theme;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final msg = error.message.isNotEmpty
        ? error.message
        : _errorTitle(error.kind);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 4, 4),
          decoration: BoxDecoration(
            color: scheme.errorContainer.withValues(alpha: 0.75),
            border: Border(
              bottom: BorderSide(color: scheme.error.withValues(alpha: 0.35)),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  container: true,
                  liveRegion: true,
                  label: _errorSummary(error),
                  child: ExcludeSemantics(
                    child: Row(
                      children: [
                        Icon(
                          _errorIcon(error.kind),
                          size: 13,
                          color: scheme.onErrorContainer,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            msg,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style:
                                (theme.textTheme.labelSmall ??
                                        const TextStyle(fontSize: 11))
                                    .copyWith(color: scheme.onErrorContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 4), trailing!],
            ],
          ),
        ),
        Expanded(child: Opacity(opacity: 0.72, child: child)),
      ],
    );
  }
}

IconData _errorIcon(pb.DashboardErrorKind kind) => switch (kind) {
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_NOT_READ_ONLY ||
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_READ_ONLY_UNAVAILABLE =>
    Icons.lock_outline,
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_CONNECTION_NOT_FOUND ||
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE =>
    Icons.link_off,
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_TIMEOUT =>
    Icons.timer_off_outlined,
  _ => Icons.error_outline,
};

String _errorTitle(pb.DashboardErrorKind kind) => switch (kind) {
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_NOT_READ_ONLY =>
    'Read-only query required',
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_TOO_LARGE => 'Result too large',
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_CONFLICT => 'Dashboard conflict',
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_UNSUPPORTED_ENGINE =>
    'Unsupported engine',
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_CONNECTION_NOT_FOUND =>
    'Connection not found',
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_UNSUPPORTED_VERSION =>
    'Unsupported version',
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_INVALID => 'Invalid configuration',
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_NOT_FOUND => 'Not found',
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_TIMEOUT => 'Query timed out',
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_QUERY_FAILED => 'Query failed',
  pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_READ_ONLY_UNAVAILABLE =>
    'Read-only mode unavailable',
  _ => 'Tile error',
};

String _errorSummary(pb.DashboardError error) {
  final title = _errorTitle(error.kind);
  final parts = <String>[
    title,
    if (error.message.isNotEmpty) error.message,
    if (error.hint.isNotEmpty) error.hint,
  ];
  return 'Error: ${parts.join('. ')}';
}
