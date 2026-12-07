import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:re_editor/re_editor.dart';

import '../../support/editor_typing.dart';

Future<String> typeCharByChar(WidgetTester tester, String text) async {
  debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
  final controller = CodeLineEditingController();
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: CodeEditor(controller: controller, autofocus: true),
      ),
    ),
  );
  await tester.pump();
  for (final char in text.split('')) {
    await typeInEditor(tester, char);
  }
  final typed = controller.text;
  debugDefaultTargetPlatformOverride = null;
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 2));
  return typed;
}

void main() {
  testWidgets('typing a closing quote steps over the auto-inserted one', (
    tester,
  ) async {
    const query = "WHERE s = 'queravue' LIMIT 20";
    expect(await typeCharByChar(tester, query), query);
  });

  testWidgets('quotes of the same kind pair up across several strings', (
    tester,
  ) async {
    const query = "SELECT 'a', 'b'";
    expect(await typeCharByChar(tester, query), query);
  });
}
