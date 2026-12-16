import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/shared/theme.dart';
import 'package:queravue/features/dashboard/presentation/charts/chart_painters.dart';
import 'package:queravue/features/dashboard/presentation/charts/dashboard_chart.dart';

import 'fixtures.dart';
import 'golden_comparator.dart';

const frame = ValueKey('frame');
Widget chart(pb.ChartData data, pb.ChartSpec spec, {bool dark = false}) =>
    Theme(
      data: dark ? darkTheme : lightTheme,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: RepaintBoundary(
            key: frame,
            child: ColoredBox(
              color: (dark ? darkTheme : lightTheme).colorScheme.surface,
              child: SizedBox(
                width: 480,
                height: 240,
                child: DashboardChart(title: 'Sales', data: data, spec: spec),
              ),
            ),
          ),
        ),
      ),
    );

Finder paintOf<T>() =>
    find.byWidgetPredicate((w) => w is CustomPaint && w.painter is T);
T painter<T>(WidgetTester t) =>
    t.widget<CustomPaint>(paintOf<T>()).painter as T;
Future<Uint8List> pixels(WidgetTester t) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(frame));
  return (await t.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData();
    image.dispose();
    return bytes!.buffer.asUint8List();
  }))!;
}

void main() {
  installChartGoldenComparator('dashboard_chart_test.dart');
  final rows = dataFor(
    ['x', 'East', 'West'],
    [
      for (final (i, v) in [3, 7, 5, 9, 8, 4, 6].indexed) [i, v, 8 - v],
    ],
  );
  for (final changeData in [true, false]) {
    testWidgets(
      'in-place ${changeData ? 'data' : 'spec'} mutation violates the snapshot contract',
      (t) async {
        final data = rows.deepCopy();
        final spec = line();
        await t.pumpWidget(chart(data, spec));
        if (changeData) {
          data.rows.first.values[1].doubleValue = 42;
        } else {
          spec.line.xColumn = 'missing';
        }
        await t.pumpWidget(chart(data, spec));
        expect(
          t.takeException().toString(),
          contains('inputs changed in place'),
        );
      },
    );
  }
  testWidgets('fresh snapshots replace cached data and mappings', (t) async {
    await t.pumpWidget(chart(rows, line()));
    final refreshed = rows.deepCopy()..rows.first.values[1].doubleValue = 42;
    await t.pumpWidget(chart(refreshed, line()));
    expect(painter<SeriesPainter>(t).geometry.y.max, 42);
    await t.pumpWidget(chart(refreshed, line()..line.xColumn = 'missing'));
    expect(find.textContaining('is missing'), findsOneWidget);
  });
  testWidgets('text categories and mixed axes give a visible mapping error', (
    t,
  ) async {
    for (final xs in [
      ['Jan', 'Feb'],
      ['1', 'Feb'],
      ['2026-01-01', '1'],
    ]) {
      await t.pumpWidget(
        chart(
          dataFor(
            ['x', 'East'],
            [
              for (final x in xs) [x, 1],
            ],
          ),
          line(),
        ),
      );
      expect(find.textContaining('Column "x" must contain'), findsOneWidget);
    }
  });
  testWidgets('empty line and bar mappings give a visible error', (t) async {
    for (final spec in [
      line()..line.yColumns.clear(),
      bar()..bar.valueColumns.clear(),
    ]) {
      await t.pumpWidget(chart(rows, spec));
      expect(
        find.textContaining('Select at least one value column'),
        findsOneWidget,
      );
    }
  });
  for (final dark in [false, true]) {
    testWidgets('long horizontal categories ${dark ? 'dark' : 'light'}', (
      t,
    ) async {
      final data = dataFor(
        ['x', 'East'],
        [
          ['United States', 42],
          ['United Kingdom', 33],
        ],
      );
      await t.pumpWidget(chart(data, bar(horizontal: true), dark: dark));
      final plot = painter<SeriesPainter>(t).geometry.plot;
      expect(plot.left - 9, greaterThanOrEqualTo(14 * 11));
      await expectLater(
        find.byKey(frame),
        matchesGoldenFile(
          'goldens/horizontal_long_${dark ? 'dark' : 'light'}.png',
        ),
      );
    });
    for (final (kind, spec) in [
      ('plain', line()),
      ('area', line(area: true)),
      ('nulls', line()),
      ('multi', line(multi: true)),
      ('vertical', bar()),
      ('horizontal', bar(horizontal: true)),
      ('grouped', bar(multi: true)),
      ('stacked', bar(multi: true, stacked: true)),
    ]) {
      final name = '${kind}_${dark ? 'dark' : 'light'}';
      testWidgets(name, (t) async {
        final data = kind == 'nulls'
            ? dataFor(
                ['x', 'East'],
                [
                  [0, 3],
                  [1, 7],
                  [2, null],
                  [3, 5],
                  [4, null],
                  [5, 6],
                  [6, 4],
                ],
              )
            : rows;
        await t.pumpWidget(chart(data, spec, dark: dark));
        await expectLater(
          find.byKey(frame),
          matchesGoldenFile('goldens/$name.png'),
        );
      });
    }
  }
  testWidgets(
    'tooltip moves without rebuilding or repainting series, and theme retains geometry',
    (t) async {
      await t.pumpWidget(chart(rows, line(multi: true)));
      final series = t.widget<CustomPaint>(paintOf<SeriesPainter>());
      final geometry = painter<SeriesPainter>(t).geometry;
      final layer = t.renderObject<RenderRepaintBoundary>(
        find
            .ancestor(
              of: paintOf<SeriesPainter>(),
              matching: find.byType(RepaintBoundary),
            )
            .first,
      );
      final asymmetric = layer.debugAsymmetricPaintCount;
      final paints = layer.debugSymmetricPaintCount;
      final mouse = await t.createGesture(kind: ui.PointerDeviceKind.mouse);
      await mouse.addPointer();
      addTearDown(mouse.removePointer);
      final origin = t.getTopLeft(find.byKey(frame));
      final blank = await pixels(t);
      await mouse.moveTo(origin + const Offset(70, 100));
      await t.pump();
      expect(painter<HoverPainter>(t).selected, 0);
      final first = await pixels(t);
      await mouse.moveTo(origin + const Offset(380, 100));
      await t.pump();
      expect(painter<HoverPainter>(t).selected, 5);
      expect(listEquals(first, await pixels(t)), isFalse);
      expect(t.widget<CustomPaint>(paintOf<SeriesPainter>()), same(series));
      expect(layer.debugSymmetricPaintCount, paints);
      expect(layer.debugAsymmetricPaintCount, greaterThan(asymmetric));
      await mouse.moveTo(Offset.zero);
      await t.pump();
      expect(listEquals(blank, await pixels(t)), isTrue);
      await t.pumpWidget(chart(rows, line(multi: true), dark: true));
      expect(painter<SeriesPainter>(t).geometry, same(geometry));
    },
  );
  testWidgets(
    '10000 points use reduced line geometry and hover retains true values',
    (t) async {
      final data = dataFor(
        ['x', 'East'],
        [
          for (var i = 0; i < 10000; i++) [i, i % 19],
        ],
      );
      await t.pumpWidget(chart(data, line()));
      final g = painter<SeriesPainter>(t).geometry;
      expect(g.xs.length, 10000);
      expect(
        g.paths.single.path.computeMetrics().single.length,
        lessThan(800 * 180),
      );
      final key = g.nearest(Offset(g.x.map(1234), 100));
      expect(key, 1234);
      expect(g.readings[key]!.single.value, 1234 % 19);
    },
  );
  testWidgets('overflow legend can scroll through named series', (t) async {
    final data = dataFor(
      ['x', 'East', 'region'],
      [
        for (var i = 0; i < 40; i++) [1, i, 'Region $i'],
      ],
    );
    final spec = line();
    spec.line.seriesColumn = 'region';
    await t.pumpWidget(chart(data, spec));
    final list = find.byType(Scrollable);
    final position = t.state<ScrollableState>(list).position;
    expect(position.maxScrollExtent, greaterThan(0));
    await t.drag(list, const Offset(-300, 0));
    await t.pumpAndSettle();
    expect(position.pixels, greaterThan(0));
  });
  testWidgets('summary and plain mapping errors', (t) async {
    await t.pumpWidget(chart(rows.deepCopy()..truncated = true, line()));
    expect(
      find.bySemanticsLabel(
        'Sales. East latest 6, min 3, max 9. 7 rows, truncated',
      ),
      findsOneWidget,
    );
    await t.pumpWidget(chart(dataFor(['x', 'East', 'East'], []), line()));
    expect(find.textContaining('"East" appears 2 times'), findsOneWidget);
    await t.pumpWidget(chart(dataFor(['x'], []), bar()));
    expect(find.textContaining('"East" is missing'), findsOneWidget);
  });
}
