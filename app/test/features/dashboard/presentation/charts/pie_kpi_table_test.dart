import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:protobuf/well_known_types/google/protobuf/struct.pbenum.dart';
import 'package:queravue/core_client/gen/queravue/v1/dashboard.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/query.pb.dart' as q;
import 'package:queravue/features/dashboard/presentation/charts/dashboard_chart.dart';
import 'package:queravue/features/dashboard/presentation/charts/kpi_tile.dart';
import 'package:queravue/features/dashboard/presentation/charts/pie_chart.dart';
import 'package:queravue/shared/theme.dart';

import 'fixtures.dart';
import 'golden_comparator.dart';

const _frame = ValueKey('frame');

Widget _chartFrame({
  String title = 'Sessions',
  pb.ChartData? data,
  required pb.ChartSpec spec,
  pb.DashboardError? error,
  double? previousValue,
  List<double?>? accumulatedPoints,
  bool dark = false,
  Size size = const Size(480, 240),
}) {
  final theme = dark ? darkTheme : lightTheme;
  return Theme(
    data: theme,
    child: Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: RepaintBoundary(
          key: _frame,
          child: ColoredBox(
            color: theme.colorScheme.surface,
            child: SizedBox(
              width: size.width,
              height: size.height,
              child: DashboardChart(
                title: title,
                data: data,
                spec: spec,
                error: error,
                previousValue: previousValue,
                accumulatedPoints: accumulatedPoints,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Finder _paintOf<T>() =>
    find.byWidgetPredicate((w) => w is CustomPaint && w.painter is T);

T _painter<T>(WidgetTester t) =>
    t.widget<CustomPaint>(_paintOf<T>()).painter as T;

Future<Uint8List> _pixels(WidgetTester t) async {
  final boundary = t.renderObject<RenderRepaintBoundary>(find.byKey(_frame));
  return (await t.runAsync(() async {
    final image = await boundary.toImage();
    final bytes = await image.toByteData();
    image.dispose();
    return bytes!.buffer.asUint8List();
  }))!;
}

double _relativeLuminance(Color c) {
  double linear(double channel) => channel <= 0.03928
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b);
}

double _contrastRatio(Color a, Color b) {
  final la = _relativeLuminance(a);
  final lb = _relativeLuminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

void main() {
  installChartGoldenComparator('pie_kpi_table_test.dart');
  final pieData = dataFor(
    ['label', 'value'],
    [
      ['Active', 42],
      ['Idle', 28],
      ['Waiting', 12],
      ['Background', 8],
    ],
  );
  final kpiData = dataFor(
    ['value'],
    [
      [94.2],
    ],
  );
  final kpiThresholds = [
    pb.KpiThreshold(atLeast: 0, tone: pb.ThresholdTone.THRESHOLD_TONE_CRITICAL),
    pb.KpiThreshold(atLeast: 90, tone: pb.ThresholdTone.THRESHOLD_TONE_WARNING),
    pb.KpiThreshold(
      atLeast: 99,
      tone: pb.ThresholdTone.THRESHOLD_TONE_POSITIVE,
    ),
  ];
  final tableData = pb.ChartData(
    columns: [
      q.Column(name: 'pid', kind: q.ValueKind.VALUE_KIND_INT),
      q.Column(name: 'user', kind: q.ValueKind.VALUE_KIND_TEXT),
      q.Column(name: 'seconds', kind: q.ValueKind.VALUE_KIND_FLOAT),
      q.Column(name: 'state', kind: q.ValueKind.VALUE_KIND_TEXT),
    ],
    rows: [
      q.Row(
        values: [
          q.Value(textValue: '101'),
          q.Value(textValue: 'postgres'),
          q.Value(doubleValue: 12.4),
          q.Value(textValue: 'active'),
        ],
      ),
      q.Row(
        values: [
          q.Value(textValue: '102'),
          q.Value(textValue: 'app'),
          q.Value(doubleValue: 3.1),
          q.Value(nullValue: NullValue.NULL_VALUE),
        ],
      ),
      q.Row(
        values: [
          q.Value(textValue: '103'),
          q.Value(textValue: 'worker'),
          q.Value(doubleValue: 0.8),
          q.Value(textValue: 'idle'),
        ],
      ),
    ],
    truncated: true,
  );

  for (final dark in [false, true]) {
    final themeSuffix = dark ? 'dark' : 'light';

    testWidgets('pie_$themeSuffix', (t) async {
      await t.pumpWidget(_chartFrame(data: pieData, spec: pie(), dark: dark));
      await expectLater(
        find.byKey(_frame),
        matchesGoldenFile('goldens/pie_$themeSuffix.png'),
      );
    });

    testWidgets('donut_$themeSuffix', (t) async {
      await t.pumpWidget(
        _chartFrame(data: pieData, spec: pie(donut: true), dark: dark),
      );
      await expectLater(
        find.byKey(_frame),
        matchesGoldenFile('goldens/donut_$themeSuffix.png'),
      );
    });

    testWidgets('kpi_$themeSuffix', (t) async {
      await t.pumpWidget(
        _chartFrame(
          title: 'Cache hit',
          data: kpiData,
          spec: kpi(
            unit: '%',
            showDelta: true,
            showSparkline: true,
            thresholds: kpiThresholds,
          ),
          previousValue: 91.0,
          accumulatedPoints: const [88.5, 90.2, null, 91.0, 93.4, 94.2],
          dark: dark,
        ),
      );
      await expectLater(
        find.byKey(_frame),
        matchesGoldenFile('goldens/kpi_$themeSuffix.png'),
      );
    });

    testWidgets('table_$themeSuffix', (t) async {
      await t.pumpWidget(
        _chartFrame(
          title: 'Queries',
          data: tableData,
          spec: table(),
          dark: dark,
        ),
      );
      await expectLater(
        find.byKey(_frame),
        matchesGoldenFile('goldens/table_$themeSuffix.png'),
      );
    });

    testWidgets('show_as_table_$themeSuffix', (t) async {
      await t.pumpWidget(_chartFrame(data: pieData, spec: pie(), dark: dark));
      await t.tap(find.bySemanticsLabel('Show as table'));
      await t.pump();
      await expectLater(
        find.byKey(_frame),
        matchesGoldenFile('goldens/show_as_table_$themeSuffix.png'),
      );
    });

    testWidgets('null_$themeSuffix', (t) async {
      await t.pumpWidget(_chartFrame(data: null, spec: kpi(), dark: dark));
      await expectLater(
        find.byKey(_frame),
        matchesGoldenFile('goldens/null_$themeSuffix.png'),
      );
    });

    testWidgets('empty_$themeSuffix', (t) async {
      await t.pumpWidget(
        _chartFrame(
          data: dataFor(['label', 'value'], []),
          spec: pie(),
          dark: dark,
        ),
      );
      await expectLater(
        find.byKey(_frame),
        matchesGoldenFile('goldens/empty_$themeSuffix.png'),
      );
    });

    testWidgets('error_$themeSuffix', (t) async {
      await t.pumpWidget(
        _chartFrame(
          data: null,
          spec: line(),
          error: pb.DashboardError(
            kind: pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_NOT_READ_ONLY,
            message: 'Statement modifies data and was refused.',
            hint: 'Use a single SELECT query on dashboards.',
          ),
          dark: dark,
        ),
      );
      await expectLater(
        find.byKey(_frame),
        matchesGoldenFile('goldens/error_$themeSuffix.png'),
      );
    });

    testWidgets('error_stale_$themeSuffix', (t) async {
      await t.pumpWidget(
        _chartFrame(
          data: pieData,
          spec: pie(donut: true),
          error: pb.DashboardError(
            kind: pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_TIMEOUT,
            message: 'Tile query timed out after 10s.',
          ),
          dark: dark,
        ),
      );
      await expectLater(
        find.byKey(_frame),
        matchesGoldenFile('goldens/error_stale_$themeSuffix.png'),
      );
    });
  }

  testWidgets(
    'pie hover paints tooltip without rebuilding or repainting pie layer, and theme retains geometry',
    (t) async {
      await t.pumpWidget(_chartFrame(data: pieData, spec: pie(donut: true)));
      final pieWidget = t.widget<CustomPaint>(_paintOf<PiePainter>());
      final geometry = _painter<PiePainter>(t).geometry;
      final layer = t.renderObject<RenderRepaintBoundary>(
        find
            .ancestor(
              of: _paintOf<PiePainter>(),
              matching: find.byType(RepaintBoundary),
            )
            .first,
      );
      final asymmetric = layer.debugAsymmetricPaintCount;
      final paints = layer.debugSymmetricPaintCount;

      final mouse = await t.createGesture(kind: ui.PointerDeviceKind.mouse);
      await mouse.addPointer();
      addTearDown(mouse.removePointer);

      final origin = t.getTopLeft(find.byKey(_frame));
      final blank = await _pixels(t);
      final ringMid = (geometry.innerRadius + geometry.outerRadius) / 2;

      await mouse.moveTo(origin + geometry.center + Offset(ringMid, 0));
      await t.pump();
      expect(_painter<PieHoverPainter>(t).selected, isNotNull);
      final first = await _pixels(t);
      expect(listEquals(blank, first), isFalse);

      await mouse.moveTo(origin + geometry.center + Offset(-ringMid, 0));
      await t.pump();
      expect(_painter<PieHoverPainter>(t).selected, isNotNull);
      expect(listEquals(first, await _pixels(t)), isFalse);

      expect(t.widget<CustomPaint>(_paintOf<PiePainter>()), same(pieWidget));
      expect(layer.debugSymmetricPaintCount, paints);
      expect(layer.debugAsymmetricPaintCount, greaterThan(asymmetric));

      await mouse.moveTo(Offset.zero);
      await t.pump();
      expect(_painter<PieHoverPainter>(t).selected, isNull);
      expect(listEquals(blank, await _pixels(t)), isTrue);

      await t.pumpWidget(
        _chartFrame(data: pieData, spec: pie(donut: true), dark: true),
      );
      expect(_painter<PiePainter>(t).geometry, same(geometry));
    },
  );

  testWidgets('pie handles zero-only, negative, null and mapping errors', (
    t,
  ) async {
    await t.pumpWidget(
      _chartFrame(
        data: dataFor(
          ['label', 'value'],
          [
            ['A', 0],
            ['B', -5],
            ['C', null],
          ],
        ),
        spec: pie(),
      ),
    );
    expect(_painter<PiePainter>(t).geometry.arcs, isEmpty);

    await t.pumpWidget(
      _chartFrame(data: dataFor(['label', 'label', 'value'], []), spec: pie()),
    );
    expect(find.textContaining('"label" appears 2 times'), findsOneWidget);

    await t.pumpWidget(_chartFrame(data: dataFor(['label'], []), spec: pie()));
    expect(find.textContaining('"value" is missing'), findsOneWidget);
  });

  test(
    'kpi threshold tone colors maintain WCAG AA contrast in light and dark',
    () {
      for (final scheme in [lightTheme.colorScheme, darkTheme.colorScheme]) {
        for (final tone in [
          pb.ThresholdTone.THRESHOLD_TONE_POSITIVE,
          pb.ThresholdTone.THRESHOLD_TONE_WARNING,
          pb.ThresholdTone.THRESHOLD_TONE_CRITICAL,
        ]) {
          final style = kpiToneStyle(scheme, tone);
          expect(
            _contrastRatio(style.foreground, scheme.surface),
            greaterThanOrEqualTo(4.5),
            reason: '${scheme.brightness} $tone vs surface',
          );
          final compositeBadge = Color.alphaBlend(
            style.badgeBackground,
            scheme.surface,
          );
          expect(
            _contrastRatio(style.foreground, compositeBadge),
            greaterThanOrEqualTo(4.5),
            reason: '${scheme.brightness} $tone vs badgeBackground',
          );
        }
      }
    },
  );

  testWidgets('kpi renders null value, optional delta, and threshold tones', (
    t,
  ) async {
    await t.pumpWidget(
      _chartFrame(
        title: 'Cache hit',
        data: dataFor(
          ['value'],
          [
            [null],
          ],
        ),
        spec: kpi(unit: '%', showDelta: true, showSparkline: true),
      ),
    );
    expect(find.text('—'), findsOneWidget);

    await t.pumpWidget(
      _chartFrame(
        title: 'Cache hit',
        data: dataFor(
          ['value'],
          [
            [99.5],
          ],
        ),
        spec: kpi(unit: '%', showDelta: true, thresholds: kpiThresholds),
        previousValue: 98.0,
      ),
    );
    expect(find.text('99.5 %'), findsOneWidget);
    expect(find.text('Positive'), findsOneWidget);
    expect(find.textContaining('+1.5 %'), findsOneWidget);
  });

  testWidgets(
    '5000-row table virtualizes rows, scrolls to end and shows truncation',
    (t) async {
      final rows = pb.ChartData(
        columns: [
          q.Column(name: 'id', kind: q.ValueKind.VALUE_KIND_INT),
          q.Column(name: 'label', kind: q.ValueKind.VALUE_KIND_TEXT),
        ],
        rows: [
          for (var i = 0; i < 5000; i++)
            q.Row(
              values: [
                q.Value(textValue: '$i'),
                q.Value(textValue: 'row-$i'),
              ],
            ),
        ],
        truncated: true,
      );
      await t.pumpWidget(_chartFrame(title: 'Rows', data: rows, spec: table()));
      expect(find.text('row-0'), findsOneWidget);
      expect(find.text('row-4999'), findsNothing);
      expect(find.text('Showing first 5,000 rows (truncated)'), findsOneWidget);

      final list = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      final scrollable = t.state<ScrollableState>(list);
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await t.pump();

      expect(find.text('row-4999'), findsOneWidget);
      expect(find.text('row-0'), findsNothing);
    },
  );

  testWidgets('table filters columns and formats NULL cells', (t) async {
    await t.pumpWidget(
      _chartFrame(
        title: 'Filtered',
        data: tableData,
        spec: table(columns: ['state', 'pid']),
      ),
    );
    expect(find.text('state'), findsOneWidget);
    expect(find.text('pid'), findsOneWidget);
    expect(find.text('user'), findsNothing);
    expect(find.text('NULL'), findsOneWidget);

    await t.pumpWidget(
      _chartFrame(
        title: 'Missing',
        data: tableData,
        spec: table(columns: ['missing']),
      ),
    );
    expect(find.textContaining('"missing" is missing'), findsOneWidget);
  });

  testWidgets(
    'Show as table toggle works on every chart type and via keyboard',
    (t) async {
      final handle = t.ensureSemantics();
      try {
        final lineData = dataFor(
          ['x', 'East'],
          [
            [1, 10],
            [2, 20],
          ],
        );
        for (final (spec, data) in [
          (line(), lineData),
          (bar(), lineData),
          (pie(), pieData),
          (kpi(), kpiData),
        ]) {
          await t.pumpWidget(_chartFrame(data: data, spec: spec));
          final toTable = find.bySemanticsLabel('Show as table');
          expect(toTable, findsOneWidget);
          expect(
            t.getSemantics(toTable).flagsCollection.isToggled,
            ui.Tristate.isFalse,
          );

          await t.tap(toTable);
          await t.pump();
          expect(find.byType(ListView), findsOneWidget);
          expect(find.text('Table view'), findsOneWidget);
          expect(
            t
                .getSemantics(find.bySemanticsLabel('Show as table'))
                .flagsCollection
                .isToggled,
            ui.Tristate.isTrue,
          );

          await t.tap(find.bySemanticsLabel('Show as table'));
          await t.pump();
          expect(
            t
                .getSemantics(find.bySemanticsLabel('Show as table'))
                .flagsCollection
                .isToggled,
            ui.Tristate.isFalse,
          );
        }

        // Keyboard activation with Tab + Enter, Space and Numpad Enter inside MaterialApp.
        await t.pumpWidget(
          MaterialApp(
            theme: lightTheme,
            home: Scaffold(
              body: SizedBox(
                width: 480,
                height: 240,
                child: DashboardChart(
                  title: 'Sessions',
                  data: pieData,
                  spec: pie(),
                ),
              ),
            ),
          ),
        );
        await t.sendKeyEvent(LogicalKeyboardKey.tab);
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pump();
        expect(
          t
              .getSemantics(find.bySemanticsLabel('Show as table'))
              .flagsCollection
              .isToggled,
          ui.Tristate.isTrue,
        );
        await t.sendKeyEvent(LogicalKeyboardKey.space);
        await t.pump();
        expect(
          t
              .getSemantics(find.bySemanticsLabel('Show as table'))
              .flagsCollection
              .isToggled,
          ui.Tristate.isFalse,
        );
        await t.sendKeyEvent(LogicalKeyboardKey.numpadEnter);
        await t.pump();
        expect(
          t
              .getSemantics(find.bySemanticsLabel('Show as table'))
              .flagsCollection
              .isToggled,
          ui.Tristate.isTrue,
        );

        // Toggle remains available when column mapping fails so user can inspect raw rows.
        await t.pumpWidget(
          _chartFrame(
            data: pieData,
            spec: pie(valueColumn: 'missing'),
          ),
        );
        expect(find.textContaining('"missing" is missing'), findsOneWidget);
        await t.tap(find.bySemanticsLabel('Show as table'));
        await t.pump();
        expect(find.text('Active'), findsOneWidget);
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'screen-reader Semantics summaries cover every chart kind and state',
    (t) async {
      final handle = t.ensureSemantics();
      try {
        // Pie (truncated)
        await t.pumpWidget(
          _chartFrame(
            title: 'States',
            data: pieData.deepCopy()..truncated = true,
            spec: pie(),
          ),
        );
        expect(
          find.bySemanticsLabel(
            'States. 4 slices, total 90, latest Background 8, min Background 8, max Active 42. 4 rows, truncated',
          ),
          findsOneWidget,
        );

        // KPI with unit, delta, sparkline min/max, threshold tone
        await t.pumpWidget(
          _chartFrame(
            title: 'Cache hit',
            data: kpiData,
            spec: kpi(
              unit: '%',
              showDelta: true,
              showSparkline: true,
              thresholds: kpiThresholds,
            ),
            previousValue: 90.0,
            accumulatedPoints: const [88.0, 90.0, 94.2],
          ),
        );
        expect(
          find.bySemanticsLabel(
            'Cache hit. latest 94.2 %, delta +4.2 % (+4.7%), min 88 %, max 94.2 %, Warning. 1 rows',
          ),
          findsOneWidget,
        );

        // Table with numeric stats and truncation
        await t.pumpWidget(
          _chartFrame(title: 'Queries', data: tableData, spec: table()),
        );
        expect(
          find.bySemanticsLabel(
            'Queries. Table with 4 columns, pid latest 103, min 101, max 103. 3 rows, truncated',
          ),
          findsOneWidget,
        );

        // Null state
        await t.pumpWidget(
          _chartFrame(title: 'Pending', data: null, spec: line()),
        );
        expect(find.bySemanticsLabel('Pending. No data yet'), findsOneWidget);

        // Empty state
        await t.pumpWidget(
          _chartFrame(
            title: 'Empty',
            data: dataFor(['label', 'value'], []),
            spec: pie(),
          ),
        );
        expect(find.bySemanticsLabel('Empty. Empty, 0 rows'), findsOneWidget);

        // Error state
        await t.pumpWidget(
          _chartFrame(
            title: 'Broken',
            data: null,
            spec: line(),
            error: pb.DashboardError(
              kind: pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_QUERY_FAILED,
              message: 'relation "x" does not exist',
            ),
          ),
        );
        expect(
          find.bySemanticsLabel(
            'Broken. Error: Query failed. relation "x" does not exist',
          ),
          findsOneWidget,
        );
      } finally {
        handle.dispose();
      }
    },
  );

  testWidgets(
    'accessibility guidelines, 2x text scaling and RTL layout pass without overflow',
    (t) async {
      final handle = t.ensureSemantics();
      try {
        for (final dark in [false, true]) {
          final theme = dark ? darkTheme : lightTheme;
          for (final (spec, data, error) in [
            (pie(donut: true), pieData, null),
            (
              kpi(
                unit: '%',
                showDelta: true,
                showSparkline: true,
                thresholds: kpiThresholds,
              ),
              kpiData,
              null,
            ),
            (table(), tableData, null),
            (
              line(),
              null,
              pb.DashboardError(
                kind: pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_NOT_READ_ONLY,
                message: 'Statement modifies data and was refused.',
                hint: 'Use a single SELECT query on dashboards.',
              ),
            ),
            (
              pie(donut: true),
              pieData,
              pb.DashboardError(
                kind: pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_TIMEOUT,
                message: 'Tile query timed out after 10s.',
              ),
            ),
          ]) {
            await t.pumpWidget(
              MaterialApp(
                theme: theme,
                home: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: 480,
                      height: 240,
                      child: DashboardChart(
                        title: 'Metric',
                        data: data,
                        spec: spec,
                        error: error,
                        previousValue: 90.0,
                        accumulatedPoints: const [88.0, 91.0, 94.2],
                      ),
                    ),
                  ),
                ),
              ),
            );
            await expectLater(t, meetsGuideline(textContrastGuideline));
            await expectLater(t, meetsGuideline(labeledTapTargetGuideline));
          }
        }

        // 2.0x system text scale + RTL layout on KPI, Table, Pie, and Error states.
        for (final (spec, data, error) in [
          (pie(donut: true), pieData, null),
          (
            kpi(
              unit: '%',
              showDelta: true,
              showSparkline: true,
              thresholds: kpiThresholds,
            ),
            kpiData,
            null,
          ),
          (table(), tableData, null),
          (
            line(),
            null,
            pb.DashboardError(
              kind: pb.DashboardErrorKind.DASHBOARD_ERROR_KIND_QUERY_FAILED,
              message: 'Scaled error message',
              hint: 'Scaled hint text',
            ),
          ),
        ]) {
          await t.pumpWidget(
            MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2.0)),
              child: Theme(
                data: lightTheme,
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: SizedBox(
                    width: 480,
                    height: 240,
                    child: DashboardChart(
                      title: 'RTL Scaled',
                      data: data,
                      spec: spec,
                      error: error,
                      previousValue: 90.0,
                      accumulatedPoints: const [88.0, 94.2],
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(t.takeException(), isNull);
        }
      } finally {
        handle.dispose();
      }
    },
  );
}
