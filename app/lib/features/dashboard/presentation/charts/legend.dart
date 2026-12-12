import 'package:flutter/material.dart';

import 'chart_series.dart';
import 'label_cache.dart';
import 'palette.dart';

class Legend extends StatelessWidget {
  const Legend({
    super.key,
    required this.series,
    required this.colors,
    required this.labels,
  });
  final List<ChartSeries> series;
  final Palette colors;
  final LabelCache labels;

  @override
  Widget build(BuildContext context) => ListView.builder(
    scrollDirection: Axis.horizontal,
    primary: false,
    padding: EdgeInsets.zero,
    itemCount: series.length,
    itemBuilder: (context, i) {
      final name = series[i].name;
      final label = labels.layout(name, colors.label, double.infinity);
      return CustomPaint(
        size: Size(label.width + 32, 30),
        painter: _LegendItem(name, colors.label, colors.series(i), labels),
      );
    },
  );
}

class _LegendItem extends CustomPainter {
  _LegendItem(this.name, this.style, this.color, this.labels);
  final String name;
  final TextStyle style;
  final Color color;
  final LabelCache labels;

  @override
  void paint(Canvas canvas, Size size) {
    final label = labels.layout(name, style, double.infinity);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 10, 10, 10),
        const Radius.circular(2),
      ),
      Paint()..color = color,
    );
    label.paint(canvas, Offset(15, 15 - label.height / 2));
  }

  @override
  bool shouldRepaint(_LegendItem old) =>
      name != old.name || color != old.color || style != old.style;
}
