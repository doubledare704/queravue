// Debug-mode, headless comparison for machines without a desktop target:
//   flutter test test/headless_bench_test.dart
// Numbers include debug-mode overhead and no rasterization; compare ratios only.
import 'dart:convert';
import 'dart:io';

import 'package:charts_spike/app.dart';
import '../integration_test/scenario.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final variant in Variant.values) {
    for (final kind in ChartKind.values) {
      testWidgets('headless ${variant.name}/${kind.name}', (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        late Map<String, Object?> m;
        m = await runChartScenario(tester, SpikeController(variant, kind), (_, action) => action(), idleMs: 50);
        final out = Directory('build/headless')..createSync(recursive: true);
        final name = '${variant.name}_${kind.name}';
        for (final key in ['img_light', 'img_dark']) {
          final b64 = m.remove(key) as String?;
          if (b64 != null) File('${out.path}/${name}_${key.substring(4)}.png').writeAsBytesSync(base64Decode(b64));
        }
        File('${out.path}/$name.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(m));
      });
    }
  }
}
