import 'package:flutter/material.dart';

class ChartStyle {
  ChartStyle({required this.series, required this.axis, required this.grid, required this.label, required this.tooltipBg, required this.tooltipText});

  factory ChartStyle.of(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    return ChartStyle(
      series: dark ? const [Color(0xFF7AB8FF), Color(0xFFFFB45C)] : const [Color(0xFF1F6FD1), Color(0xFFD9780F)],
      axis: scheme.outline,
      grid: scheme.outlineVariant.withValues(alpha: 0.5),
      label: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11),
      tooltipBg: scheme.inverseSurface,
      tooltipText: TextStyle(color: scheme.onInverseSurface, fontSize: 11),
    );
  }

  final List<Color> series;
  final Color axis;
  final Color grid;
  final TextStyle label;
  final Color tooltipBg;
  final TextStyle tooltipText;

  @override
  bool operator ==(Object other) =>
      other is ChartStyle && other.axis == axis && other.label == label && other.series[0] == series[0];

  @override
  int get hashCode => Object.hash(axis, label, series[0]);
}

class LabelCache {
  final _painters = <String, TextPainter>{};
  TextStyle? _style;

  TextPainter get(String text, TextStyle style) {
    if (style != _style) {
      for (final p in _painters.values) {
        p.dispose();
      }
      _painters.clear();
      _style = style;
    }
    if (_painters.length > 256) {
      for (final p in _painters.values) {
        p.dispose();
      }
      _painters.clear();
    }
    return _painters.putIfAbsent(text, () => TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr)..layout());
  }

  void dispose() {
    for (final p in _painters.values) {
      p.dispose();
    }
    _painters.clear();
  }
}

const plotInsets = EdgeInsets.fromLTRB(44, 8, 12, 22);

void paintAxes(Canvas canvas, Rect plot, ChartStyle style, LabelCache labels,
    {required List<(double, String)> xTicks, required List<(double, String)> yTicks}) {
  final grid = Paint()
    ..color = style.grid
    ..strokeWidth = 1;
  for (final (y, text) in yTicks) {
    canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
    final tp = labels.get(text, style.label);
    tp.paint(canvas, Offset(plot.left - tp.width - 6, y - tp.height / 2));
  }
  final axis = Paint()
    ..color = style.axis
    ..strokeWidth = 1;
  canvas.drawLine(plot.bottomLeft, plot.bottomRight, axis);
  for (final (x, text) in xTicks) {
    canvas.drawLine(Offset(x, plot.bottom), Offset(x, plot.bottom + 4), axis);
    final tp = labels.get(text, style.label);
    tp.paint(canvas, Offset(x - tp.width / 2, plot.bottom + 6));
  }
}

void paintTooltip(Canvas canvas, Size size, Offset anchor, List<String> lines, ChartStyle style) {
  final painters = [
    for (final l in lines) TextPainter(text: TextSpan(text: l, style: style.tooltipText), textDirection: TextDirection.ltr)..layout(),
  ];
  final w = painters.fold<double>(0, (m, p) => p.width > m ? p.width : m) + 16;
  final h = painters.fold<double>(0, (s, p) => s + p.height) + 12;
  var left = anchor.dx + 12;
  if (left + w > size.width) left = anchor.dx - 12 - w;
  final top = (anchor.dy - h / 2).clamp(0.0, size.height - h);
  final box = RRect.fromRectAndRadius(Rect.fromLTWH(left, top, w, h), const Radius.circular(4));
  canvas.drawRRect(box, Paint()..color = style.tooltipBg);
  var y = top + 6;
  for (final p in painters) {
    p.paint(canvas, Offset(left + 8, y));
    y += p.height;
    p.dispose();
  }
}
