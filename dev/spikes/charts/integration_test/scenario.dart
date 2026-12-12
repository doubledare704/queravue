import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:charts_spike/app.dart';

typedef Traced = Future<void> Function(String key, Future<void> Function() action);

class StepTimes {
  final _ms = <String, List<double>>{};

  /// Pumps the frame that applies [step]'s change, inside a `qv_step` timeline
  /// span so frame_stats.py can tell these frames from settle frames.
  Future<void> pump(WidgetTester t, String step) async {
    final sw = Stopwatch()..start();
    developer.Timeline.startSync('qv_step', arguments: {'step': step});
    await t.pump();
    developer.Timeline.finishSync();
    (_ms[step] ??= []).add(sw.elapsedMicroseconds / 1000);
  }

  Map<String, Object> summary() => {
        for (final e in _ms.entries) e.key: _stats(e.value),
      };

  static Map<String, Object> _stats(List<double> v) {
    final s = [...v]..sort();
    double pct(double p) => s[((s.length - 1) * p).round()];
    return {'n': s.length, 'p50': pct(.5), 'p95': pct(.95), 'max': s.last};
  }
}

int rssMb() => ProcessInfo.currentRss ~/ (1 << 20);

Future<void> idle(WidgetTester t, int ms) async {
  final end = DateTime.now().add(Duration(milliseconds: ms));
  while (DateTime.now().isBefore(end)) {
    await t.pump(const Duration(milliseconds: 16));
  }
}

Future<String> snapshot(WidgetTester t) async {
  final rb = t.renderObject<RenderRepaintBoundary>(find.descendant(of: find.byKey(const ValueKey('chart')), matching: find.byType(RepaintBoundary)).first);
  final png = await t.runAsync(() async {
    final img = await rb.toImage(pixelRatio: 1);
    final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return bytes!.buffer.asUint8List();
  });
  return base64Encode(png!);
}

Future<Map<String, Object?>> runChartScenario(WidgetTester t, SpikeController c, Traced traced, {int idleMs = 1000}) async {
  final m = <String, Object?>{'variant': c.variant.name, 'kind': c.kind.name};
  final times = StepTimes();

  await t.pumpWidget(const MaterialApp(home: SizedBox()));
  await idle(t, idleMs);
  m['rss_blank_mb'] = rssMb();

  await traced('open', () async {
    final sw = Stopwatch()..start();
    await t.pumpWidget(SpikeApp(controller: c));
    m['open_first_frame_ms'] = sw.elapsedMicroseconds / 1000;
    await idle(t, 300);
  });
  await idle(t, idleMs);
  m['rss_open_mb'] = rssMb();

  final rect = t.getRect(find.byKey(const ValueKey('chart')));
  m['chart_size'] = '${rect.width.round()}x${rect.height.round()}';
  if (rect.size != chartSize) {
    throw StateError('chart is ${rect.size}, expected $chartSize: enlarge the window');
  }
  final mouse = TestPointer(1, PointerDeviceKind.mouse);
  await t.sendEventToBinding(mouse.hover(rect.centerLeft + const Offset(60, 0)));
  await traced('hover', () async {
    for (var i = 0; i < 400; i++) {
      final x = rect.left + 60 + (rect.width - 80) * (i / 399);
      final y = rect.top + rect.height * (0.3 + 0.4 * ((i % 40) / 40));
      await t.sendEventToBinding(mouse.hover(Offset(x, y)));
      await times.pump(t, 'hover');
    }
  });
  await t.sendEventToBinding(mouse.hover(rect.bottomRight + const Offset(50, 50)));
  await t.pump();

  await traced('refresh', () async {
    for (var i = 0; i < 20; i++) {
      c.refresh();
      await times.pump(t, 'refresh');
      await t.pump(const Duration(milliseconds: 16));
    }
  });
  await idle(t, idleMs);
  m['rss_after_refresh_mb'] = rssMb();

  m['img_light'] = await snapshot(t);
  await traced('theme', () async {
    for (var i = 0; i < 6; i++) {
      c.toggleTheme();
      await times.pump(t, 'theme');
      await idle(t, 200);
    }
  });
  c.toggleTheme();
  await idle(t, 400);
  m['img_dark'] = await snapshot(t);

  m['rss_end_mb'] = rssMb();
  m['rss_peak_mb'] = ProcessInfo.maxRss ~/ (1 << 20);
  m['step_ms'] = times.summary();
  return m;
}
