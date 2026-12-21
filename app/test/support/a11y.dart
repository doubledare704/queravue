import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/shared/theme.dart';

typedef PumpScreen = Future<void> Function(
  WidgetTester tester,
  ThemeData theme,
);

void testScreenAccessibility(String screen, PumpScreen pump) {
  group(screen, () {
    for (final (name, theme) in [('light', lightTheme), ('dark', darkTheme)]) {
      testWidgets('meets contrast and label guidelines ($name)', (
        tester,
      ) async {
        final semantics = tester.ensureSemantics();
        await pump(tester, theme);
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        semantics.dispose();
      });
    }
    // A RenderFlex overflow is reported as a test failure.
    testWidgets('lays out at 200% text scale', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pump(tester, lightTheme);
    });
  });
}

void useWindow(WidgetTester tester, [Size size = const Size(1280, 800)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget dialogLauncher(WidgetBuilder dialog) => Scaffold(
  body: Builder(
    builder: (context) => TextButton(
      onPressed: () => showDialog<void>(context: context, builder: dialog),
      child: const Text('open'),
    ),
  ),
);

Future<void> openDialog(WidgetTester tester) async {
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}
