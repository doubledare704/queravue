import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/datasets.dart';
import 'chart_scale.dart';
import 'chart_style.dart';
import 'lttb.dart';

class LineGeometry {
  LineGeometry(this.data, Size size) : plot = plotInsets.deflateRect(Offset.zero & size) {
    var lo = double.infinity, hi = -double.infinity;
    for (final s in data.series) {
      for (final v in s.ys) {
        if (v < lo) lo = v;
        if (v > hi) hi = v;
      }
    }
    yTickValues = niceTicks(lo, hi, 5);
    final y0 = math.min(lo, yTickValues.first), y1 = math.max(hi, yTickValues.last);
    x = LinearScale(data.xs.first, data.xs.last, plot.left, plot.right);
    y = LinearScale(y0, y1, plot.bottom, plot.top);
    final threshold = (plot.width * 2).round();
    visible = [for (final s in data.series) lttbIndices(data.xs, s.ys, threshold)];
    xTickValues = timeTicks(data.xs.first, data.xs.last, math.max(2, plot.width ~/ 90));
  }

  final XYData data;
  final Rect plot;
  late final LinearScale x, y;
  late final List<List<int>> visible;
  late final List<double> yTickValues, xTickValues;
}

class OwnLineChart extends StatefulWidget {
  const OwnLineChart({super.key, required this.data});
  final XYData data;

  @override
  State<OwnLineChart> createState() => _OwnLineChartState();
}

class _OwnLineChartState extends State<OwnLineChart> {
  final _hover = ValueNotifier<int?>(null);
  final _labels = LabelCache();
  LineGeometry? _geometry;

  LineGeometry _geometryFor(Size size) {
    final g = _geometry;
    if (g != null && identical(g.data, widget.data) && g.plot == plotInsets.deflateRect(Offset.zero & size)) return g;
    return _geometry = LineGeometry(widget.data, size);
  }

  @override
  void dispose() {
    _hover.dispose();
    _labels.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = ChartStyle.of(context);
    return LayoutBuilder(builder: (context, box) {
      final g = _geometryFor(box.biggest);
      return MouseRegion(
        onHover: (e) => _hover.value = g.plot.contains(e.localPosition) ? nearestIndex(g.data.xs, g.x.invert(e.localPosition.dx)) : null,
        onExit: (_) => _hover.value = null,
        child: Stack(children: [
          RepaintBoundary(child: CustomPaint(size: box.biggest, isComplex: true, painter: _SeriesPainter(g, style, _labels))),
          CustomPaint(size: box.biggest, painter: _HoverPainter(g, style, _labels, _hover)),
        ]),
      );
    });
  }
}

class _SeriesPainter extends CustomPainter {
  _SeriesPainter(this.g, this.style, this.labels);
  final LineGeometry g;
  final ChartStyle style;
  final LabelCache labels;

  @override
  void paint(Canvas canvas, Size size) {
    paintAxes(canvas, g.plot, style, labels,
        xTicks: [for (final t in g.xTickValues) (g.x.map(t), formatTime(t))],
        yTicks: [for (final t in g.yTickValues) (g.y.map(t), formatNumber(t))]);
    canvas.save();
    canvas.clipRect(g.plot);
    for (var s = 0; s < g.data.series.length; s++) {
      final ys = g.data.series[s].ys;
      final idx = g.visible[s];
      final path = Path()..moveTo(g.x.map(g.data.xs[idx[0]]), g.y.map(ys[idx[0]]));
      for (var k = 1; k < idx.length; k++) {
        path.lineTo(g.x.map(g.data.xs[idx[k]]), g.y.map(ys[idx[k]]));
      }
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..strokeJoin = StrokeJoin.round
            ..color = style.series[s % style.series.length]);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SeriesPainter old) => !identical(old.g, g) || old.style != style;
}

class _HoverPainter extends CustomPainter {
  _HoverPainter(this.g, this.style, this.labels, this.hover) : super(repaint: hover);
  final LineGeometry g;
  final ChartStyle style;
  final LabelCache labels;
  final ValueNotifier<int?> hover;

  @override
  void paint(Canvas canvas, Size size) {
    final i = hover.value;
    if (i == null) return;
    final x = g.x.map(g.data.xs[i]);
    canvas.drawLine(Offset(x, g.plot.top), Offset(x, g.plot.bottom), Paint()..color = style.axis);
    final lines = [formatTime(g.data.xs[i])];
    var anchorY = g.plot.center.dy;
    for (var s = 0; s < g.data.series.length; s++) {
      final v = g.data.series[s].ys[i];
      final y = g.y.map(v);
      anchorY = y;
      canvas.drawCircle(Offset(x, y), 3.5, Paint()..color = style.series[s % style.series.length]);
      lines.add('${g.data.series[s].name}: ${v.toStringAsFixed(2)}');
    }
    paintTooltip(canvas, size, Offset(x, anchorY), lines, style);
  }

  @override
  bool shouldRepaint(_HoverPainter old) => !identical(old.g, g) || old.style != style;
}
