import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'chart_format.dart';
import 'chart_geometry.dart';
import 'label_cache.dart';
import 'palette.dart';

class ChartTooltip {
  static void paint(
    Canvas canvas,
    ChartGeometry g,
    double key,
    Palette colors,
    LabelCache labels,
    Offset pointer,
  ) {
    final d = g.data;
    final plot = g.plot;
    final pos = g.x.map(key);
    final start = d.horizontal ? Offset(plot.left, pos) : Offset(pos, plot.top);
    final end = d.horizontal
        ? Offset(plot.right, pos)
        : Offset(pos, plot.bottom);
    canvas.drawLine(start, end, Paint()..color = colors.scheme.outline);
    final values = g.readings[key]!;
    final limit = ((g.size.height - 34) ~/ 18).clamp(1, 120);
    final lines = [
      d.bar
          ? d.categories[key.toInt()]
          : d.time
          ? ChartFormat.time(key)
          : ChartFormat.reading(key),
    ];
    final fraction = d.horizontal
        ? (pointer.dx - plot.left) / plot.width
        : (pointer.dy - plot.top) / plot.height;
    final offset = math.max(0, ((values.length - limit) * fraction).round());
    if (values.length > limit) {
      lines[0] =
          '${lines.first}  ${offset + 1}–${offset + limit} of ${values.length}';
    }
    for (final reading in values.skip(offset).take(limit)) {
      final v = reading.value;
      lines.add(
        '${d.series[reading.series].name}: ${v == null ? '—' : ChartFormat.reading(v)}',
      );
      if (!d.bar && v != null) {
        canvas.drawCircle(
          Offset(pos, g.y.map(v)),
          3.5,
          Paint()..color = colors.series(reading.series),
        );
      }
    }
    final layouts = [
      for (final line in lines)
        labels.layout(line, colors.tooltip, g.size.width - 32),
    ];
    final lineHeight = math.max(
      18.0,
      layouts.map((l) => l.height + 4).reduce(math.max),
    );
    final w = layouts.map((l) => l.width).reduce(math.max) + 24,
        h = lines.length * lineHeight + 12;
    final anchor = d.horizontal
        ? Offset(plot.center.dx, pos)
        : Offset(pos, plot.center.dy);
    final x = math.max(
      0.0,
      anchor.dx + w + 12 <= g.size.width ? anchor.dx + 12 : anchor.dx - w - 12,
    );
    final y = (anchor.dy - h / 2).clamp(0.0, g.size.height - h).toDouble();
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
}
