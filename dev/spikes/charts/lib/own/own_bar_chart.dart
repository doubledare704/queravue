import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data/datasets.dart';
import 'chart_scale.dart';
import 'chart_style.dart';

class BarGeometry {
  BarGeometry(this.data, Size size) : plot = plotInsets.deflateRect(Offset.zero & size) {
    var hi = 0.0;
    for (final s in data.series) {
      for (final v in s.ys) {
        if (v > hi) hi = v;
      }
    }
    yTickValues = niceTicks(0, hi, 5);
    y = LinearScale(0, math.max(hi, yTickValues.last), plot.bottom, plot.top);
    band = plot.width / data.length;
    final every = math.max(1, (data.length * 60 / plot.width).ceil());
    xTickIndices = [for (var i = 0; i < data.length; i += every) i];
  }

  final BarData data;
  final Rect plot;
  late final LinearScale y;
  late final double band;
  late final List<double> yTickValues;
  late final List<int> xTickIndices;

  Rect barRect(int category, int series) {
    final n = data.series.length;
    final inner = band * 0.8;
    final w = inner / n;
    final left = plot.left + category * band + band * 0.1 + series * w;
    return Rect.fromLTRB(left, y.map(data.series[series].ys[category]), left + math.max(w, 0.5), plot.bottom);
  }

  int? categoryAt(Offset p) {
    if (!plot.contains(p)) return null;
    return ((p.dx - plot.left) / band).floor().clamp(0, data.length - 1);
  }
}

class OwnBarChart extends StatefulWidget {
  const OwnBarChart({super.key, required this.data});
  final BarData data;

  @override
  State<OwnBarChart> createState() => _OwnBarChartState();
}

class _OwnBarChartState extends State<OwnBarChart> {
  final _hover = ValueNotifier<int?>(null);
  final _labels = LabelCache();
  BarGeometry? _geometry;

  BarGeometry _geometryFor(Size size) {
    final g = _geometry;
    if (g != null && identical(g.data, widget.data) && g.plot == plotInsets.deflateRect(Offset.zero & size)) return g;
    return _geometry = BarGeometry(widget.data, size);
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
        onHover: (e) => _hover.value = g.categoryAt(e.localPosition),
        onExit: (_) => _hover.value = null,
        child: Stack(children: [
          RepaintBoundary(child: CustomPaint(size: box.biggest, isComplex: true, painter: _BarsPainter(g, style, _labels))),
          CustomPaint(size: box.biggest, painter: _BarHoverPainter(g, style, _labels, _hover)),
        ]),
      );
    });
  }
}

class _BarsPainter extends CustomPainter {
  _BarsPainter(this.g, this.style, this.labels);
  final BarGeometry g;
  final ChartStyle style;
  final LabelCache labels;

  @override
  void paint(Canvas canvas, Size size) {
    paintAxes(canvas, g.plot, style, labels,
        xTicks: [for (final i in g.xTickIndices) (g.plot.left + (i + 0.5) * g.band, g.data.categories[i])],
        yTicks: [for (final t in g.yTickValues) (g.y.map(t), formatNumber(t))]);
    for (var s = 0; s < g.data.series.length; s++) {
      final path = Path();
      for (var c = 0; c < g.data.length; c++) {
        path.addRect(g.barRect(c, s));
      }
      canvas.drawPath(path, Paint()..color = style.series[s % style.series.length]);
    }
  }

  @override
  bool shouldRepaint(_BarsPainter old) => !identical(old.g, g) || old.style != style;
}

class _BarHoverPainter extends CustomPainter {
  _BarHoverPainter(this.g, this.style, this.labels, this.hover) : super(repaint: hover);
  final BarGeometry g;
  final ChartStyle style;
  final LabelCache labels;
  final ValueNotifier<int?> hover;

  @override
  void paint(Canvas canvas, Size size) {
    final c = hover.value;
    if (c == null) return;
    final left = g.plot.left + c * g.band;
    canvas.drawRect(Rect.fromLTWH(left, g.plot.top, math.max(g.band, 1), g.plot.height), Paint()..color = style.axis.withValues(alpha: 0.25));
    final lines = [
      g.data.categories[c],
      for (final s in g.data.series) '${s.name}: ${s.ys[c].toStringAsFixed(1)}',
    ];
    paintTooltip(canvas, size, Offset(left + g.band / 2, g.y.map(g.data.series.first.ys[c])), lines, style);
  }

  @override
  bool shouldRepaint(_BarHoverPainter old) => !identical(old.g, g) || old.style != style;
}
