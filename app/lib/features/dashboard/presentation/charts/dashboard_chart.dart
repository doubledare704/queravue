import 'package:flutter/material.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;

import 'chart_geometry.dart';
import 'chart_painters.dart';
import 'chart_series.dart';
import 'label_cache.dart';
import 'legend.dart';
import 'palette.dart';

/// Treat data and spec as immutable snapshots. Pass new instances on refresh.
class DashboardChart extends StatefulWidget {
  const DashboardChart({
    super.key,
    required this.title,
    required this.data,
    required this.spec,
  });
  final String title;
  final pb.ChartData data;
  final pb.ChartSpec spec;
  @override
  State<DashboardChart> createState() => _DashboardChartState();
}

class _DashboardChartState extends State<DashboardChart> {
  final _hover = ValueNotifier<Offset?>(null);
  final _labels = LabelCache();
  ChartGeometry? _geometry;
  ChartSeriesData? _series;
  int? _debugInputHash;

  @override
  void didUpdateWidget(DashboardChart oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.data, oldWidget.data) ||
        widget.spec != oldWidget.spec) {
      _geometry = null;
      _series = null;
    }
  }

  @override
  void dispose() {
    _hover.dispose();
    _labels.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Palette(Theme.of(context).colorScheme);
    final spec = widget.spec;
    if (!spec.hasLine() && !spec.hasBar()) return const SizedBox.shrink();
    assert(() {
      final hash = Object.hash(widget.data, spec);
      assert(
        _series == null || _debugInputHash == hash,
        'DashboardChart inputs changed in place. Pass new data and spec snapshots.',
      );
      _debugInputHash = hash;
      return true;
    }());
    final ChartSeriesData series;
    try {
      series = _series ??= spec.hasLine()
          ? ChartSeriesData.line(widget.data, spec.line)
          : ChartSeriesData.bar(widget.data, spec.bar);
    } on ChartMappingError catch (error) {
      return Text(error.toString());
    }
    return RepaintBoundary(
      child: Semantics(
        label: '${widget.title}. ${series.summary}',
        child: LayoutBuilder(
          builder: (context, box) {
            final size = box.biggest;
            if (_geometry?.size != size) {
              _geometry = ChartGeometry(series, size);
            }
            final g = _geometry!;
            return MouseRegion(
              onHover: (e) => _hover.value = e.localPosition,
              onExit: (_) => _hover.value = null,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  RepaintBoundary(
                    child: CustomPaint(
                      isComplex: true,
                      painter: SeriesPainter(g, colors, _labels),
                    ),
                  ),
                  if (!g.plot.isEmpty && series.series.isNotEmpty)
                    Positioned(
                      left: g.plot.left,
                      top: 0,
                      width: g.plot.width,
                      height: 30,
                      child: Legend(
                        series: series.series,
                        colors: colors,
                        labels: _labels,
                      ),
                    ),
                  CustomPaint(
                    painter: HoverPainter(g, colors, _labels, _hover),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
