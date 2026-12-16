import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;

import 'chart_format.dart';
import 'chart_values.dart';
import 'palette.dart';

typedef KpiToneStyle = ({
  Color foreground,
  Color badgeBackground,
  IconData? icon,
  String? label,
});

KpiToneStyle kpiToneStyle(ColorScheme scheme, pb.ThresholdTone tone) {
  final dark = scheme.brightness == Brightness.dark;
  switch (tone) {
    case pb.ThresholdTone.THRESHOLD_TONE_POSITIVE:
      final fg = dark ? const Color(0xFF6DD58C) : const Color(0xFF146C2E);
      return (
        foreground: fg,
        badgeBackground: fg.withValues(alpha: dark ? 0.16 : 0.12),
        icon: Icons.check_circle_outline,
        label: 'Positive',
      );
    case pb.ThresholdTone.THRESHOLD_TONE_WARNING:
      final fg = dark ? const Color(0xFFFFB74D) : const Color(0xFF8A4B00);
      return (
        foreground: fg,
        badgeBackground: fg.withValues(alpha: dark ? 0.16 : 0.12),
        icon: Icons.warning_amber_rounded,
        label: 'Warning',
      );
    case pb.ThresholdTone.THRESHOLD_TONE_CRITICAL:
      final fg = scheme.error;
      return (
        foreground: fg,
        badgeBackground: fg.withValues(alpha: dark ? 0.16 : 0.12),
        icon: Icons.error_outline,
        label: 'Critical',
      );
    case pb.ThresholdTone.THRESHOLD_TONE_UNSPECIFIED:
      return (
        foreground: scheme.onSurface,
        badgeBackground: Colors.transparent,
        icon: null,
        label: null,
      );
  }
  return (
    foreground: scheme.onSurface,
    badgeBackground: Colors.transparent,
    icon: null,
    label: null,
  );
}

class KpiData {
  KpiData._({
    required this.value,
    required this.unit,
    required this.formattedValue,
    required this.delta,
    required this.deltaPercent,
    required this.tone,
    required this.sparkline,
    required this.rows,
    required this.truncated,
    required this.summary,
  });

  final double? value;
  final String unit;
  final String formattedValue;
  final double? delta;
  final double? deltaPercent;
  final pb.ThresholdTone tone;
  final List<double?> sparkline;
  final int rows;
  final bool truncated;
  final String summary;

  bool get hasSparkline => sparkline.any((v) => v != null);

  factory KpiData.fromProto(
    pb.ChartData data,
    pb.KpiChart spec, {
    double? previousValue,
    List<double?>? accumulatedPoints,
  }) {
    if (spec.valueColumn.isEmpty) {
      throw const ChartMappingError('Select a value column.');
    }
    final vi = resolveChartColumn(data, spec.valueColumn);
    final double? value = data.rows.isEmpty
        ? null
        : chartNumber(chartCellAt(data.rows.first, vi));
    final formattedValue = value == null
        ? '—'
        : ChartFormat.number(value, unit: spec.unit);

    double? delta;
    if (spec.showDelta &&
        value != null &&
        previousValue != null &&
        previousValue.isFinite) {
      final rawDelta = value - previousValue;
      delta = rawDelta == 0
          ? 0.0
          : double.parse(rawDelta.toStringAsPrecision(10));
    }
    final double? deltaPercent = delta != null && previousValue != 0
        ? (delta / previousValue!.abs()) * 100
        : null;

    var tone = pb.ThresholdTone.THRESHOLD_TONE_UNSPECIFIED;
    if (value != null && spec.thresholds.isNotEmpty) {
      final ordered =
          [
            for (final (i, t) in spec.thresholds.indexed)
              if (t.atLeast.isFinite) (i, t),
          ]..sort((a, b) {
            final cmp = a.$2.atLeast.compareTo(b.$2.atLeast);
            return cmp != 0 ? cmp : a.$1.compareTo(b.$1);
          });
      for (final (_, t) in ordered) {
        if (value >= t.atLeast) tone = t.tone;
      }
    }

    final sparkline = spec.showSparkline && accumulatedPoints != null
        ? [
            for (final p in accumulatedPoints)
              p != null && p.isFinite ? p : null,
          ]
        : const <double?>[];

    double? low, high;
    for (final v in [...sparkline, value]) {
      if (v == null) continue;
      low = math.min(low ?? v, v);
      high = math.max(high ?? v, v);
    }

    String formatOpt(double? v) =>
        v == null ? 'no value' : ChartFormat.number(v, unit: spec.unit);
    final pctSummary = deltaPercent == null
        ? ''
        : ' (${deltaPercent > 0 ? '+' : ''}${deltaPercent.toStringAsFixed(1)}%)';
    final deltaSummary = delta == null
        ? ''
        : ', delta ${delta > 0 ? '+' : ''}${ChartFormat.number(delta, unit: spec.unit)}$pctSummary';
    final toneLabel = switch (tone) {
      pb.ThresholdTone.THRESHOLD_TONE_POSITIVE => ', Positive',
      pb.ThresholdTone.THRESHOLD_TONE_WARNING => ', Warning',
      pb.ThresholdTone.THRESHOLD_TONE_CRITICAL => ', Critical',
      _ => '',
    };
    final summary =
        'latest ${formatOpt(value)}$deltaSummary, min ${formatOpt(low)}, max ${formatOpt(high)}$toneLabel. '
        '${data.rows.length} rows${data.truncated ? ', truncated' : ''}';

    return KpiData._(
      value: value,
      unit: spec.unit,
      formattedValue: formattedValue,
      delta: delta,
      deltaPercent: deltaPercent,
      tone: tone,
      sparkline: sparkline,
      rows: data.rows.length,
      truncated: data.truncated,
      summary: summary,
    );
  }
}

class KpiTile extends StatelessWidget {
  const KpiTile({super.key, required this.data, required this.colors});

  final KpiData data;
  final Palette colors;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = colors.scheme;
    final tone = kpiToneStyle(scheme, data.tone);
    final lineColor = data.tone == pb.ThresholdTone.THRESHOLD_TONE_UNSPECIFIED
        ? colors.series(0)
        : tone.foreground;
    final badgeStyle =
        (theme.textTheme.labelSmall ?? const TextStyle(fontSize: 11)).copyWith(
          color: tone.foreground,
          fontWeight: FontWeight.w600,
        );

    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        16,
        12,
        16,
        data.truncated ? 28 : 12,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tone.label != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 36, bottom: 6),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: tone.badgeBackground,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (tone.icon != null) ...[
                        Icon(tone.icon, size: 13, color: tone.foreground),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          tone.label!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: badgeStyle,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            const SizedBox(height: 18),
          Flexible(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 32),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    data.formattedValue,
                    semanticsLabel: data.value == null ? 'No value' : null,
                    maxLines: 1,
                    style:
                        (theme.textTheme.displaySmall ??
                                const TextStyle(fontSize: 34))
                            .copyWith(
                              color: tone.foreground,
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                  ),
                ),
              ),
            ),
          ),
          if (data.delta != null) ...[
            const SizedBox(height: 6),
            _DeltaRow(
              delta: data.delta!,
              deltaPercent: data.deltaPercent,
              unit: data.unit,
              scheme: scheme,
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (data.hasSparkline) ...[
            const SizedBox(height: 8),
            Expanded(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 68),
                child: Semantics(
                  label: 'Sparkline trend',
                  excludeSemantics: true,
                  child: RepaintBoundary(
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: _KpiSparklinePainter(
                        points: data.sparkline,
                        lineColor: lineColor,
                        baselineColor: scheme.outlineVariant.withValues(
                          alpha: 0.6,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ] else
            const Spacer(),
        ],
      ),
    );
  }
}

class _DeltaRow extends StatelessWidget {
  const _DeltaRow({
    required this.delta,
    required this.deltaPercent,
    required this.unit,
    required this.scheme,
    this.style,
  });

  final double delta;
  final double? deltaPercent;
  final String unit;
  final ColorScheme scheme;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final icon = delta > 0
        ? Icons.arrow_upward
        : delta < 0
        ? Icons.arrow_downward
        : Icons.remove;
    final sign = delta > 0 ? '+' : '';
    final formatted = ChartFormat.number(delta, unit: unit);
    final pct = deltaPercent == null
        ? ''
        : ' (${deltaPercent! > 0 ? '+' : ''}${deltaPercent!.toStringAsFixed(1)}%)';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: scheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            '$sign$formatted$pct vs previous',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: (style ?? const TextStyle(fontSize: 12)).copyWith(
              color: scheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

class _KpiSparklinePainter extends CustomPainter {
  _KpiSparklinePainter({
    required this.points,
    required this.lineColor,
    required this.baselineColor,
  });

  final List<double?> points;
  final Color lineColor;
  final Color baselineColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;

    final baselineY = size.height - 2.0;
    canvas.drawLine(
      Offset(0, baselineY),
      Offset(size.width, baselineY),
      Paint()
        ..color = baselineColor
        ..strokeWidth = 1,
    );

    final valid = [
      for (final p in points)
        if (p != null && p.isFinite) p,
    ];
    if (valid.isEmpty) return;

    var low = valid.reduce(math.min);
    var high = valid.reduce(math.max);
    if ((high - low).abs() < 1e-9) {
      final pad = low == 0 ? 1.0 : low.abs() * 0.2;
      low -= pad;
      high += pad;
    }

    const topPad = 4.0;
    final plotHeight = math.max(1.0, baselineY - topPad - 2.0);

    final segments = <List<Offset>>[];
    var current = <Offset>[];
    for (var i = 0; i < points.length; i++) {
      final v = points[i];
      if (v == null || !v.isFinite) {
        if (current.isNotEmpty) {
          segments.add(current);
          current = <Offset>[];
        }
        continue;
      }
      final dx = points.length == 1
          ? size.width / 2
          : (i / (points.length - 1)) * size.width;
      final t = ((v - low) / (high - low)).clamp(0.0, 1.0);
      final dy = topPad + plotHeight * (1.0 - t);
      current.add(Offset(dx, dy));
    }
    if (current.isNotEmpty) segments.add(current);

    final stroke = Paint()
      ..color = lineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()..color = lineColor.withValues(alpha: 0.14);
    final dot = Paint()..color = lineColor;

    for (final segment in segments) {
      if (segment.length == 1) {
        canvas.drawCircle(segment.single, 2.5, dot);
        continue;
      }
      final line = Path()..moveTo(segment.first.dx, segment.first.dy);
      for (var i = 1; i < segment.length; i++) {
        line.lineTo(segment[i].dx, segment[i].dy);
      }
      final area = Path.from(line)
        ..lineTo(segment.last.dx, baselineY)
        ..lineTo(segment.first.dx, baselineY)
        ..close();
      canvas.drawPath(area, fill);
      canvas.drawPath(line, stroke);
    }

    if (segments.isNotEmpty && segments.last.isNotEmpty) {
      canvas.drawCircle(segments.last.last, 2.5, dot);
    }
  }

  @override
  bool shouldRepaint(_KpiSparklinePainter old) =>
      old.points != points ||
      old.lineColor != lineColor ||
      old.baselineColor != baselineColor;
}
