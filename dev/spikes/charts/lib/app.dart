import 'package:flutter/material.dart';

import 'data/datasets.dart';
import 'flchart/fl_variants.dart';
import 'own/own_bar_chart.dart';
import 'own/own_line_chart.dart';

/// Size every run must measure at; the scenario refuses any other.
const chartSize = Size(960, 420);

enum Variant { own, fl }

enum ChartKind { line, bar }

class SpikeController extends ChangeNotifier {
  SpikeController(this.variant, this.kind);
  final Variant variant;
  final ChartKind kind;
  bool dark = false;
  int _seed = 17;
  XYData line = timeSeries();
  BarData bars = categoryBars();

  void toggleTheme() {
    dark = !dark;
    notifyListeners();
  }

  void refresh() {
    _seed++;
    line = timeSeries(seed: _seed);
    bars = categoryBars(seed: _seed);
    notifyListeners();
  }
}

class SpikeApp extends StatelessWidget {
  const SpikeApp({super.key, required this.controller});
  final SpikeController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData(colorSchemeSeed: Colors.indigo),
        darkTheme: ThemeData(colorSchemeSeed: Colors.indigo, brightness: Brightness.dark),
        themeMode: controller.dark ? ThemeMode.dark : ThemeMode.light,
        home: Scaffold(
          body: Center(
            child: SizedBox.fromSize(
              key: const ValueKey('chart'),
              size: chartSize,
              child: RepaintBoundary(child: _chart()),
            ),
          ),
        ),
      ),
    );
  }

  Widget _chart() => switch ((controller.variant, controller.kind)) {
        (Variant.own, ChartKind.line) => OwnLineChart(data: controller.line),
        (Variant.own, ChartKind.bar) => OwnBarChart(data: controller.bars),
        (Variant.fl, ChartKind.line) => FlLineVariant(data: controller.line),
        (Variant.fl, ChartKind.bar) => FlBarVariant(data: controller.bars),
      };
}
