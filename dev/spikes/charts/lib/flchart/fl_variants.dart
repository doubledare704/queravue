import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../data/datasets.dart';
import '../own/chart_scale.dart';
import '../own/chart_style.dart';

FlTitlesData _titles(ChartStyle style, {required double xInterval, required String Function(double) xLabel}) {
  const none = AxisTitles(sideTitles: SideTitles(showTitles: false));
  return FlTitlesData(
    topTitles: none,
    rightTitles: none,
    leftTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 40,
        getTitlesWidget: (v, meta) => SideTitleWidget(meta: meta, child: Text(formatNumber(v), style: style.label)),
      ),
    ),
    bottomTitles: AxisTitles(
      sideTitles: SideTitles(
        showTitles: true,
        reservedSize: 22,
        interval: xInterval,
        getTitlesWidget: (v, meta) => SideTitleWidget(meta: meta, child: Text(xLabel(v), style: style.label)),
      ),
    ),
  );
}

class FlLineVariant extends StatelessWidget {
  const FlLineVariant({super.key, required this.data});
  final XYData data;

  @override
  Widget build(BuildContext context) {
    final style = ChartStyle.of(context);
    final span = data.xs.last - data.xs.first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 12, 0),
      child: LineChart(
        duration: Duration.zero,
        LineChartData(
          minX: data.xs.first,
          maxX: data.xs.last,
          gridData: FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: style.grid, strokeWidth: 1)),
          borderData: FlBorderData(show: false),
          titlesData: _titles(style, xInterval: span / 6, xLabel: formatTime),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => style.tooltipBg,
              getTooltipItems: (spots) => [
                for (final s in spots) LineTooltipItem('${data.series[s.barIndex].name}: ${s.y.toStringAsFixed(2)}', style.tooltipText),
              ],
            ),
          ),
          lineBarsData: [
            for (var s = 0; s < data.series.length; s++)
              LineChartBarData(
                spots: [for (var i = 0; i < data.length; i++) FlSpot(data.xs[i], data.series[s].ys[i])],
                barWidth: 1.5,
                color: style.series[s % style.series.length],
                dotData: const FlDotData(show: false),
              ),
          ],
        ),
      ),
    );
  }
}

class FlBarVariant extends StatelessWidget {
  const FlBarVariant({super.key, required this.data});
  final BarData data;

  @override
  Widget build(BuildContext context) {
    final style = ChartStyle.of(context);
    return LayoutBuilder(builder: (context, box) {
      final band = math.max(0.0, box.maxWidth - 56) / data.length;
      final rod = math.max(0.5, band * 0.8 / data.series.length);
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 12, 0),
        child: BarChart(
          duration: Duration.zero,
          BarChartData(
            alignment: BarChartAlignment.spaceAround,
            gridData: FlGridData(drawVerticalLine: false, getDrawingHorizontalLine: (_) => FlLine(color: style.grid, strokeWidth: 1)),
            borderData: FlBorderData(show: false),
            titlesData: _titles(style, xInterval: math.max(1, (data.length / 12).ceilToDouble()), xLabel: (v) => data.categories[v.toInt().clamp(0, data.length - 1)]),
            barTouchData: BarTouchData(touchTooltipData: BarTouchTooltipData(getTooltipColor: (_) => style.tooltipBg)),
            barGroups: [
              for (var c = 0; c < data.length; c++)
                BarChartGroupData(x: c, barsSpace: 0, barRods: [
                  for (var s = 0; s < data.series.length; s++)
                    BarChartRodData(toY: data.series[s].ys[c], width: rod, color: style.series[s % style.series.length], borderRadius: BorderRadius.zero),
                ]),
            ],
          ),
        ),
      );
    });
  }
}
