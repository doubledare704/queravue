import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../domain/monitor_models.dart';

List<List<Offset>> computeSparklineSegments(
  List<SparklinePoint> points,
  Size size, {
  required MetricUnit unit,
  int? windowStartMs,
  int? windowEndMs,
}) {
  if (points.isEmpty || size.width <= 0 || size.height <= 0) return const [];

  final validValues = <double>[
    for (final p in points)
      if (p.value != null && p.value!.isFinite) p.value!,
  ];
  if (validValues.isEmpty) return const [];

  var minY = validValues.reduce(math.min);
  var maxY = validValues.reduce(math.max);
  if (unit == MetricUnit.percent) {
    minY = math.min(0.0, minY);
    maxY = math.max(1.0, maxY);
  }
  if ((maxY - minY).abs() < 1e-9) {
    final pad = minY == 0 ? 1.0 : (minY.abs() * 0.25);
    minY -= pad;
    maxY += pad;
  }

  final useTimeAxis =
      windowStartMs != null &&
      windowEndMs != null &&
      windowEndMs > windowStartMs;
  final startMs = windowStartMs ?? 0;
  final spanMs = useTimeAxis ? (windowEndMs - startMs).toDouble() : 1.0;

  const topPad = 3.0;
  const bottomPad = 3.0;
  final plotHeight = math.max(1.0, size.height - topPad - bottomPad);

  final segments = <List<Offset>>[];
  var current = <Offset>[];

  for (var i = 0; i < points.length; i++) {
    final point = points[i];
    final val = point.value;
    if (val == null || !val.isFinite) {
      if (current.isNotEmpty) {
        segments.add(current);
        current = <Offset>[];
      }
      continue;
    }

    final dx = useTimeAxis
        ? (((point.unixMs - startMs) / spanMs).clamp(0.0, 1.0)) * size.width
        : points.length == 1
        ? size.width
        : (i / (points.length - 1)) * size.width;
    final normalizedY = ((val - minY) / (maxY - minY)).clamp(0.0, 1.0);
    final dy = topPad + plotHeight * (1.0 - normalizedY);
    current.add(Offset(dx, dy));
  }

  if (current.isNotEmpty) {
    segments.add(current);
  }
  return segments;
}

class SparklinePainter extends CustomPainter {
  SparklinePainter({
    required this.points,
    required this.unit,
    required this.lineColor,
    required this.baselineColor,
    this.windowStartMs,
    this.windowEndMs,
  });

  final List<SparklinePoint> points;
  final MetricUnit unit;
  final Color lineColor;
  final Color baselineColor;
  final int? windowStartMs;
  final int? windowEndMs;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final baselinePaint = Paint()
      ..color = baselineColor
      ..strokeWidth = 1;
    final baselineY = size.height - 1.5;
    canvas.drawLine(
      Offset(0, baselineY),
      Offset(size.width, baselineY),
      baselinePaint,
    );

    final segments = computeSparklineSegments(
      points,
      size,
      unit: unit,
      windowStartMs: windowStartMs,
      windowEndMs: windowEndMs,
    );
    if (segments.isEmpty) return;

    final linePaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          lineColor.withValues(alpha: 0.22),
          lineColor.withValues(alpha: 0.02),
        ],
      ).createShader(Offset.zero & size);

    final dotPaint = Paint()
      ..color = lineColor
      ..style = PaintingStyle.fill;

    for (final segment in segments) {
      if (segment.length == 1) {
        canvas.drawCircle(segment.first, 2.2, dotPaint);
        continue;
      }
      final linePath = Path()..moveTo(segment.first.dx, segment.first.dy);
      for (var i = 1; i < segment.length; i++) {
        linePath.lineTo(segment[i].dx, segment[i].dy);
      }

      final fillPath = Path.from(linePath)
        ..lineTo(segment.last.dx, baselineY)
        ..lineTo(segment.first.dx, baselineY)
        ..close();
      canvas.drawPath(fillPath, fillPaint);
      canvas.drawPath(linePath, linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant SparklinePainter oldDelegate) =>
      oldDelegate.points != points ||
      oldDelegate.unit != unit ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.baselineColor != baselineColor ||
      oldDelegate.windowStartMs != windowStartMs ||
      oldDelegate.windowEndMs != windowEndMs;
}
