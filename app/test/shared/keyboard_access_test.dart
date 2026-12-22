import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/shared/widgets/keyboard_access.dart';

import '../support/a11y.dart';

void main() {
  testWidgets('arrows move the selection and Enter activates it', (
    tester,
  ) async {
    int? selected;
    final activated = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) => RowSelectionKeys(
            rowCount: 2,
            selected: selected,
            onSelect: (row) => setState(() => selected = row),
            onActivate: activated.add,
            child: const SizedBox(width: 100, height: 100),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(selected, 1);
    expect(activated, [1]);
  });

  testWidgets('Shift+F10 opens the context menu of the focused row', (
    tester,
  ) async {
    var opened = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: ContextMenuKeys(
            onOpen: (_) => opened++,
            child: InkWell(onTap: () {}, child: const Text('row')),
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shift);
    await tester.sendKeyEvent(LogicalKeyboardKey.f10);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shift);
    expect(opened, 1);
  });

  testWidgets('Control Tab leaves an editor that consumes Tab', (tester) async {
    final editor = FocusNode();
    addTearDown(editor.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Column(
            children: [
              EditorFocusExit(
                label: 'Editor',
                child: Focus(
                  focusNode: editor,
                  autofocus: true,
                  onKeyEvent: (_, event) =>
                      event.logicalKey == LogicalKeyboardKey.tab &&
                          !HardwareKeyboard.instance.isControlPressed
                      ? KeyEventResult.handled
                      : KeyEventResult.ignored,
                  child: const Text('code'),
                ),
              ),
              TextButton(onPressed: () {}, child: const Text('next')),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pump();
    expect(editor.hasFocus, isFalse);
  });

  testWidgets('Escape closes a dialog and focus returns to the trigger', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: dialogLauncher(
          (_) => AlertDialog(
            actions: [
              TextButton(
                autofocus: true,
                onPressed: () {},
                child: const Text('inside'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final trigger = FocusManager.instance.primaryFocus;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('inside'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('inside'), findsNothing);
    expect(FocusManager.instance.primaryFocus, trigger);
  });
}
