import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'chart_geometry.dart';
import 'chart_tooltip.dart';
import 'label_cache.dart';
import 'palette.dart';

class SeriesPainter extends CustomPainter {
  SeriesPainter(this.geometry, this.colors, this.labels);
  final ChartGeometry geometry;
  final Palette colors;
  final LabelCache labels;
  @override
  void paint(Canvas canvas, Size size) {
    final g = geometry;
    final plot = g.plot;
    if (plot.isEmpty) return;
    final grid = Paint()
      ..color = colors.scheme.outlineVariant.withValues(alpha: .55);
    for (final (y, text) in g.left) {
      if (!g.data.horizontal) {
        canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      }
      final label = labels.layout(text, colors.label, plot.left - 9);
      label.paint(
        canvas,
        Offset(plot.left - label.width - 7, y - label.height / 2),
      );
    }
    var last = -1.0;
    for (final (x, text) in g.bottom) {
      if (g.data.horizontal) {
        canvas.drawLine(Offset(x, plot.top), Offset(x, plot.bottom), grid);
      }
      final label = labels.layout(
        text,
        colors.label,
        math.min(116, size.width - 4),
      );
      final start = math.min(x - label.width / 2, size.width - label.width - 2);
      if (start < last) continue;
      label.paint(canvas, Offset(start, plot.bottom + 6));
      last = start + label.width + 6;
    }
    canvas.save();
    canvas.clipRect(plot.inflate(2));
    for (final (i, shape) in g.paths.indexed) {
      final paint = Paint()..color = colors.series(i);
      if (g.data.area) {
        canvas.drawPath(
          shape.fill,
          Paint()..color = paint.color.withValues(alpha: .18),
        );
      }
      for (final point in shape.dots) {
        canvas.drawCircle(point, 2, paint);
      }
      if (!g.data.bar) {
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.75
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round;
      }
      canvas.drawPath(shape.path, paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SeriesPainter old) =>
      old.geometry != geometry || old.colors.scheme != colors.scheme;
}

class HoverPainter extends CustomPainter {
  HoverPainter(this.geometry, this.colors, this.labels, this.hover)
    : super(repaint: hover);
  final ChartGeometry geometry;
  final Palette colors;
  final LabelCache labels;
  final ValueNotifier<Offset?> hover;
  double? get selected =>
      hover.value == null ? null : geometry.nearest(hover.value!);
  @override
  void paint(Canvas canvas, Size size) {
    final key = selected;
    if (key != null) {
      ChartTooltip.paint(canvas, geometry, key, colors, labels, hover.value!);
    }
  }

  @override
  bool hitTest(Offset position) => false;

  @override
  bool shouldRepaint(HoverPainter old) =>
      old.geometry != geometry ||
      old.colors.scheme != colors.scheme ||
      old.hover != hover;
}
