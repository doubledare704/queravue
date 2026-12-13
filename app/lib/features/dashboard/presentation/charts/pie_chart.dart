import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;

import 'chart_format.dart';
import 'chart_values.dart';
import 'label_cache.dart';
import 'legend.dart';
import 'palette.dart';

class PieSlice {
  const PieSlice({
    required this.label,
    required this.value,
    required this.fraction,
    required this.colorIndex,
  });
  final String label;
  final double value;
  final double fraction;
  final int colorIndex;
}

class PieChartData {
  PieChartData._({
    required this.slices,
    required this.total,
    required this.donut,
    required this.rows,
    required this.truncated,
    required this.summary,
  });

  final List<PieSlice> slices;
  final double total;
  final bool donut;
  final int rows;
  final bool truncated;
  final String summary;

  factory PieChartData.fromProto(pb.ChartData data, pb.PieChart spec) {
    if (spec.labelColumn.isEmpty) {
      throw const ChartMappingError('Select a label column.');
    }
    if (spec.valueColumn.isEmpty) {
      throw const ChartMappingError('Select a value column.');
    }
    final li = resolveChartColumn(data, spec.labelColumn);
    final vi = resolveChartColumn(data, spec.valueColumn);

    final raw = <({String label, double value})>[];
    var total = 0.0;
    for (final row in data.rows) {
      final value = chartNumber(chartCellAt(row, vi));
      if (value == null || value < 0) continue;
      raw.add((label: chartLabel(chartCellAt(row, li)), value: value));
      total += value;
    }

    final slices = <PieSlice>[
      for (final (i, entry) in raw.indexed)
        PieSlice(
          label: entry.label,
          value: entry.value,
          fraction: total > 0 ? entry.value / total : 0,
          colorIndex: i,
        ),
    ];

    final String summary;
    if (total <= 0 || slices.isEmpty) {
      summary =
          'No positive values, latest no value, min no value, max no value. ${data.rows.length} rows${data.truncated ? ', truncated' : ''}';
    } else {
      var minSlice = slices.first;
      var maxSlice = slices.first;
      for (final s in slices.skip(1)) {
        if (s.value < minSlice.value) minSlice = s;
        if (s.value > maxSlice.value) maxSlice = s;
      }
      final latest = slices.last;
      summary =
          '${slices.length} ${slices.length == 1 ? 'slice' : 'slices'}, '
          'total ${ChartFormat.number(total)}, '
          'latest ${latest.label} ${ChartFormat.number(latest.value)}, '
          'min ${minSlice.label} ${ChartFormat.number(minSlice.value)}, '
          'max ${maxSlice.label} ${ChartFormat.number(maxSlice.value)}. '
          '${data.rows.length} rows${data.truncated ? ', truncated' : ''}';
    }

    return PieChartData._(
      slices: slices,
      total: total,
      donut: spec.donut,
      rows: data.rows.length,
      truncated: data.truncated,
      summary: summary,
    );
  }
}

typedef PieArc = ({
  int sliceIndex,
  double startOffset,
  double sweepAngle,
  Path path,
});

class PieGeometry {
  PieGeometry(
    this.data,
    this.size, {
    this.textDirection = TextDirection.ltr,
  }) {
    final vertical = size.width >= 280;
    verticalLegend = vertical;
    final bottomReserve = data.truncated ? 28.0 : 12.0;
    final rtl = textDirection == TextDirection.rtl;
    if (vertical) {
      final legendWidth = (size.width * 0.40).clamp(120.0, 200.0);
      if (rtl) {
        legendRect = Rect.fromLTRB(
          8,
          34,
          legendWidth + 8,
          math.max(34.0, size.height - 12),
        );
        chartRect = Rect.fromLTRB(
          legendWidth + 16,
          12,
          math.max(legendWidth + 16, size.width - 12),
          math.max(12.0, size.height - bottomReserve),
        );
      } else {
        chartRect = Rect.fromLTRB(
          12,
          12,
          math.max(12.0, size.width - legendWidth - 16),
          math.max(12.0, size.height - bottomReserve),
        );
        legendRect = Rect.fromLTRB(
          size.width - legendWidth - 8,
          34,
          size.width - 8,
          math.max(34.0, size.height - 12),
        );
      }
    } else {
      legendRect = rtl
          ? Rect.fromLTRB(40, 4, math.max(40.0, size.width - 12), 34)
          : Rect.fromLTRB(12, 4, math.max(12.0, size.width - 40), 34);
      chartRect = Rect.fromLTRB(
        12,
        36,
        math.max(12.0, size.width - 12),
        math.max(36.0, size.height - bottomReserve),
      );
    }

    final diameter = math.max(
      0.0,
      math.min(chartRect.width, chartRect.height) - 8,
    );
    outerRadius = diameter / 2;
    innerRadius = data.donut ? outerRadius * 0.56 : 0.0;
    center = chartRect.center;
    if (outerRadius <= 0 || data.total <= 0) return;

    final positive = [
      for (final s in data.slices)
        if (s.value > 0) s,
    ];
    if (positive.length == 1) {
      final path = Path()
        ..addOval(Rect.fromCircle(center: center, radius: outerRadius));
      if (data.donut && innerRadius > 0) {
        path
          ..fillType = PathFillType.evenOdd
          ..addOval(Rect.fromCircle(center: center, radius: innerRadius));
      }
      arcs.add((
        sliceIndex: positive.single.colorIndex,
        startOffset: 0,
        sweepAngle: 2 * math.pi,
        path: path,
      ));
      return;
    }

    final outerBox = Rect.fromCircle(center: center, radius: outerRadius);
    final innerBox = Rect.fromCircle(center: center, radius: innerRadius);
    var offset = 0.0;
    for (final slice in positive) {
      final sweep = slice.fraction * 2 * math.pi;
      final startAngle = -math.pi / 2 + offset;
      final path = Path();
      if (data.donut && innerRadius > 0) {
        path
          ..arcTo(outerBox, startAngle, sweep, true)
          ..arcTo(innerBox, startAngle + sweep, -sweep, false)
          ..close();
      } else {
        path
          ..moveTo(center.dx, center.dy)
          ..arcTo(outerBox, startAngle, sweep, false)
          ..close();
      }
      arcs.add((
        sliceIndex: slice.colorIndex,
        startOffset: offset,
        sweepAngle: sweep,
        path: path,
      ));
      offset += sweep;
    }
  }

  final PieChartData data;
  final Size size;
  final TextDirection textDirection;
  late final Rect chartRect;
  late final Rect legendRect;
  late final bool verticalLegend;
  late final Offset center;
  late final double outerRadius;
  late final double innerRadius;
  final arcs = <PieArc>[];

  int? hitTest(Offset point) {
    if (arcs.isEmpty || outerRadius <= 0) return null;
    final delta = point - center;
    final dist = delta.distance;
    if (dist > outerRadius || (data.donut && dist < innerRadius)) return null;
    if (arcs.length == 1) return arcs.single.sliceIndex;
    var angle = math.atan2(delta.dy, delta.dx) + math.pi / 2;
    if (angle < 0) angle += 2 * math.pi;
    for (final arc in arcs) {
      if (angle >= arc.startOffset &&
          angle <= arc.startOffset + arc.sweepAngle) {
        return arc.sliceIndex;
      }
    }
    return arcs.last.sliceIndex;
  }
}

class PiePainter extends CustomPainter {
  PiePainter(
    this.geometry,
    this.colors,
    this.labels, {
    this.textScaler = TextScaler.noScaling,
    this.textDirection = TextDirection.ltr,
  });
  final PieGeometry geometry;
  final Palette colors;
  final LabelCache labels;
  final TextScaler textScaler;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry;
    if (g.outerRadius <= 0) return;

    if (g.data.total <= 0 || g.arcs.isEmpty) {
      final stroke = Paint()
        ..color = colors.scheme.outlineVariant
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2;
      canvas.drawCircle(g.center, g.outerRadius, stroke);
      if (g.data.donut && g.innerRadius > 0) {
        canvas.drawCircle(g.center, g.innerRadius, stroke);
      }
      final empty = labels.layout(
        'No positive values',
        colors.label,
        math.max(0.0, g.chartRect.width - 16),
        textScaler: textScaler,
        textDirection: textDirection,
      );
      empty.paint(
        canvas,
        Offset(g.center.dx - empty.width / 2, g.center.dy - empty.height / 2),
      );
      return;
    }

    for (final arc in g.arcs) {
      canvas.drawPath(
        arc.path,
        Paint()..color = colors.series(arc.sliceIndex),
      );
    }
    if (g.arcs.length > 1) {
      final separator = Paint()
        ..color = colors.scheme.surface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.butt;
      for (final arc in g.arcs) {
        final angle = -math.pi / 2 + arc.startOffset;
        final cos = math.cos(angle);
        final sin = math.sin(angle);
        canvas.drawLine(
          Offset(
            g.center.dx + cos * g.innerRadius,
            g.center.dy + sin * g.innerRadius,
          ),
          Offset(
            g.center.dx + cos * g.outerRadius,
            g.center.dy + sin * g.outerRadius,
          ),
          separator,
        );
      }
    }

    if (g.data.donut && g.innerRadius >= 26) {
      final maxCenterWidth = math.max(0.0, g.innerRadius * 1.7);
      final totalStyle = TextStyle(
        color: colors.scheme.onSurface,
        fontSize: (g.innerRadius * 0.34).clamp(11.0, 20.0),
        fontWeight: FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
      );
      final totalPainter = labels.layout(
        ChartFormat.number(g.data.total, compact: true),
        totalStyle,
        maxCenterWidth,
        textScaler: textScaler,
        textDirection: textDirection,
      );
      if (g.innerRadius >= 38) {
        final caption = labels.layout(
          'Total',
          colors.label,
          maxCenterWidth,
          textScaler: textScaler,
          textDirection: textDirection,
        );
        final blockHeight = caption.height + totalPainter.height + 2;
        final top = g.center.dy - blockHeight / 2;
        caption.paint(
          canvas,
          Offset(g.center.dx - caption.width / 2, top),
        );
        totalPainter.paint(
          canvas,
          Offset(
            g.center.dx - totalPainter.width / 2,
            top + caption.height + 2,
          ),
        );
      } else {
        totalPainter.paint(
          canvas,
          Offset(
            g.center.dx - totalPainter.width / 2,
            g.center.dy - totalPainter.height / 2,
          ),
        );
      }
    }
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final g = geometry;
    if (g.outerRadius <= 0) return const [];
    if (g.data.total <= 0 || g.arcs.isEmpty) {
      return [
        CustomPainterSemantics(
          rect: g.chartRect,
          properties: const SemanticsProperties(label: 'No positive values'),
        ),
      ];
    }
    return [
      for (final arc in g.arcs)
        CustomPainterSemantics(
          rect: arc.path.getBounds(),
          properties: SemanticsProperties(
            label:
                '${g.data.slices[arc.sliceIndex].label}: '
                '${ChartFormat.number(g.data.slices[arc.sliceIndex].value)} '
                '(${(g.data.slices[arc.sliceIndex].fraction * 100).toStringAsFixed(1)}%)',
          ),
        ),
      if (g.data.donut)
        CustomPainterSemantics(
          rect: Rect.fromCircle(center: g.center, radius: g.innerRadius),
          properties: SemanticsProperties(
            label: 'Total ${ChartFormat.number(g.data.total)}',
          ),
        ),
    ];
  };

  @override
  bool shouldRepaint(PiePainter old) =>
      old.geometry != geometry ||
      old.colors.scheme != colors.scheme ||
      old.textScaler != textScaler ||
      old.textDirection != textDirection;
}

class PieHoverPainter extends CustomPainter {
  PieHoverPainter(
    this.geometry,
    this.colors,
    this.labels,
    this.hover, {
    this.textScaler = TextScaler.noScaling,
    this.textDirection = TextDirection.ltr,
  }) : super(repaint: hover);
  final PieGeometry geometry;
  final Palette colors;
  final LabelCache labels;
  final ValueNotifier<Offset?> hover;
  final TextScaler textScaler;
  final TextDirection textDirection;

  int? get selected =>
      hover.value == null ? null : geometry.hitTest(hover.value!);

  @override
  void paint(Canvas canvas, Size size) {
    final index = selected;
    final pointer = hover.value;
    if (index == null || pointer == null) return;
    final arc = geometry.arcs.where((a) => a.sliceIndex == index).firstOrNull;
    if (arc == null) return;

    canvas.drawPath(
      arc.path,
      Paint()..color = colors.scheme.onSurface.withValues(alpha: 0.14),
    );
    canvas.drawPath(
      arc.path,
      Paint()
        ..color = colors.scheme.surface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawPath(
      arc.path,
      Paint()
        ..color = colors.scheme.onSurface
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.75
        ..strokeJoin = StrokeJoin.round,
    );

    final slice = geometry.data.slices[index];
    final lines = [
      slice.label,
      '${ChartFormat.number(slice.value)} (${(slice.fraction * 100).toStringAsFixed(1)}%)',
    ];
    final maxWidth = math.max(40.0, size.width - 32);
    final layouts = [
      for (final line in lines)
        labels.layout(
          line,
          colors.tooltip,
          maxWidth,
          textScaler: textScaler,
          textDirection: textDirection,
        ),
    ];
    final lineHeight = math.max(
      18.0,
      layouts.map((l) => l.height + 4).reduce(math.max),
    );
    final w = layouts.map((l) => l.width).reduce(math.max) + 24;
    final h = lines.length * lineHeight + 12;
    final x = (pointer.dx + 12 + w <= size.width
            ? pointer.dx + 12
            : pointer.dx - w - 12)
        .clamp(0.0, math.max(0.0, size.width - w))
        .toDouble();
    final y = (pointer.dy - h - 8 >= 0 ? pointer.dy - h - 8 : pointer.dy + 12)
        .clamp(0.0, math.max(0.0, size.height - h))
        .toDouble();

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, w, h),
        const Radius.circular(6),
      ),
      Paint()..color = colors.scheme.inverseSurface,
    );
    for (final (i, l) in layouts.indexed) {
      l.paint(
        canvas,
        Offset(x + 12, y + 6 + (i + 0.5) * lineHeight - l.height / 2),
      );
    }
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(PieHoverPainter old) =>
      old.geometry != geometry ||
      old.colors.scheme != colors.scheme ||
      old.hover != hover ||
      old.textScaler != textScaler ||
      old.textDirection != textDirection;
}

class PieChartView extends StatefulWidget {
  const PieChartView({
    super.key,
    required this.data,
    required this.colors,
    required this.labels,
  });

  final PieChartData data;
  final Palette colors;
  final LabelCache labels;

  @override
  State<PieChartView> createState() => _PieChartViewState();
}

class _PieChartViewState extends State<PieChartView> {
  final _hover = ValueNotifier<Offset?>(null);
  PieGeometry? _geometry;

  @override
  void didUpdateWidget(PieChartView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.data, oldWidget.data)) {
      _geometry = null;
    }
  }

  @override
  void dispose() {
    _hover.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = box.biggest;
        if (_geometry?.size != size ||
            !identical(_geometry?.data, widget.data) ||
            _geometry?.textDirection != textDirection) {
          _geometry = PieGeometry(
            widget.data,
            size,
            textDirection: textDirection,
          );
        }
        final g = _geometry!;
        final legendEntries = <LegendEntry>[
          for (final s in widget.data.slices)
            (
              label: s.label,
              detail: widget.data.total > 0
                  ? '${(s.fraction * 100).toStringAsFixed(0)}%'
                  : ChartFormat.number(s.value),
            ),
        ];
        return MouseRegion(
          onHover: (e) => _hover.value = e.localPosition,
          onExit: (_) => _hover.value = null,
          child: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(
                child: CustomPaint(
                  isComplex: true,
                  painter: PiePainter(
                    g,
                    widget.colors,
                    widget.labels,
                    textScaler: textScaler,
                    textDirection: textDirection,
                  ),
                ),
              ),
              if (!g.legendRect.isEmpty && legendEntries.isNotEmpty)
                Positioned.fromRect(
                  rect: g.legendRect,
                  child: Legend.entries(
                    entries: legendEntries,
                    colors: widget.colors,
                    labels: widget.labels,
                    scrollDirection: g.verticalLegend
                        ? Axis.vertical
                        : Axis.horizontal,
                  ),
                ),
              CustomPaint(
                painter: PieHoverPainter(
                  g,
                  widget.colors,
                  widget.labels,
                  _hover,
                  textScaler: textScaler,
                  textDirection: textDirection,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
