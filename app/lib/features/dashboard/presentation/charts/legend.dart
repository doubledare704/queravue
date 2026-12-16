import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'chart_series.dart';
import 'label_cache.dart';
import 'palette.dart';

typedef LegendEntry = ({String label, String? detail});

class Legend extends StatelessWidget {
  Legend({
    super.key,
    required List<ChartSeries> series,
    required this.colors,
    required this.labels,
    this.scrollDirection = Axis.horizontal,
  }) : entries = [for (final s in series) (label: s.name, detail: null)];

  const Legend.entries({
    super.key,
    required this.entries,
    required this.colors,
    required this.labels,
    this.scrollDirection = Axis.horizontal,
  });

  final List<LegendEntry> entries;
  final Palette colors;
  final LabelCache labels;
  final Axis scrollDirection;

  @override
  Widget build(BuildContext context) {
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    final detailStyle = colors.label.copyWith(
      color: colors.scheme.onSurface,
      fontWeight: FontWeight.w500,
    );
    if (scrollDirection == Axis.vertical) {
      final itemHeight = math.max(24.0, textScaler.scale(14.0) + 10.0);
      return LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 160.0;
          return ListView.builder(
            scrollDirection: Axis.vertical,
            primary: false,
            padding: EdgeInsets.zero,
            itemExtent: itemHeight,
            itemCount: entries.length,
            itemBuilder: (context, i) {
              final entry = entries[i];
              return Semantics(
                container: true,
                label: entry.detail == null
                    ? entry.label
                    : '${entry.label}, ${entry.detail}',
                child: ExcludeSemantics(
                  child: CustomPaint(
                    size: Size(width, itemHeight),
                    painter: _LegendItem(
                      entry,
                      colors.label,
                      detailStyle,
                      colors.series(i),
                      labels,
                      vertical: true,
                      textScaler: textScaler,
                      textDirection: textDirection,
                    ),
                  ),
                ),
              );
            },
          );
        },
      );
    }
    final barHeight = math.max(30.0, textScaler.scale(14.0) + 14.0);
    return ListView.builder(
      scrollDirection: Axis.horizontal,
      primary: false,
      padding: EdgeInsets.zero,
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final entry = entries[i];
        final text = entry.detail == null
            ? entry.label
            : '${entry.label} (${entry.detail})';
        final label = labels.layout(
          text,
          colors.label,
          double.infinity,
          textScaler: textScaler,
          textDirection: textDirection,
        );
        return Semantics(
          container: true,
          label: entry.detail == null
              ? entry.label
              : '${entry.label}, ${entry.detail}',
          child: ExcludeSemantics(
            child: CustomPaint(
              size: Size(label.width + 32, barHeight),
              painter: _LegendItem(
                (label: text, detail: null),
                colors.label,
                detailStyle,
                colors.series(i),
                labels,
                vertical: false,
                textScaler: textScaler,
                textDirection: textDirection,
              ),
            ),
          ),
        );
      },
    );
  }
}

class _LegendItem extends CustomPainter {
  _LegendItem(
    this.entry,
    this.style,
    this.detailStyle,
    this.color,
    this.labels, {
    required this.vertical,
    required this.textScaler,
    required this.textDirection,
  });
  final LegendEntry entry;
  final TextStyle style;
  final TextStyle detailStyle;
  final Color color;
  final LabelCache labels;
  final bool vertical;
  final TextScaler textScaler;
  final TextDirection textDirection;

  @override
  void paint(Canvas canvas, Size size) {
    final cy = size.height / 2;
    final rtl = textDirection == TextDirection.rtl;
    final swatchLeft = rtl ? size.width - 10 : 0.0;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(swatchLeft, cy - 5, 10, 10),
        const Radius.circular(2),
      ),
      Paint()..color = color,
    );
    final detail = entry.detail;
    double reservedEnd = 0;
    if (vertical && detail != null && detail.isNotEmpty) {
      final detailPainter = labels.layout(
        detail,
        detailStyle,
        math.max(0.0, size.width * 0.45),
        textScaler: textScaler,
        textDirection: textDirection,
      );
      reservedEnd = detailPainter.width + 8;
      final detailX = rtl ? 0.0 : size.width - detailPainter.width;
      detailPainter.paint(
        canvas,
        Offset(detailX, cy - detailPainter.height / 2),
      );
    }
    final maxLabelWidth = vertical
        ? math.max(0.0, size.width - 16 - reservedEnd)
        : double.infinity;
    final label = labels.layout(
      entry.label,
      style,
      maxLabelWidth,
      textScaler: textScaler,
      textDirection: textDirection,
    );
    final labelX = rtl ? size.width - 15 - label.width : 15.0;
    label.paint(canvas, Offset(labelX, cy - label.height / 2));
  }

  @override
  bool shouldRepaint(_LegendItem old) =>
      entry != old.entry ||
      color != old.color ||
      style != old.style ||
      detailStyle != old.detailStyle ||
      vertical != old.vertical ||
      textScaler != old.textScaler ||
      textDirection != old.textDirection;
}
