import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/features/updates/data/updater.dart';
import 'package:queravue/features/updates/presentation/update_dialogs.dart';

class _FakeUpdater implements Updater {
  _FakeUpdater({this.available = true, this.automatic});

  final bool available;
  bool? automatic;
  int checks = 0;
  bool beta = false;

  @override
  Future<UpdaterStatus?> status() async =>
      available ? UpdaterStatus(automaticChecks: automatic, beta: beta) : null;

  @override
  Future<void> setAutomaticChecks(bool enabled) async => automatic = enabled;

  @override
  Future<void> setBeta(bool enabled) async => beta = enabled;

  @override
  Future<void> checkNow() async => checks++;
}

Future<void> _pump(WidgetTester tester, Updater updater, Widget home) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [updaterProvider.overrideWithValue(updater)],
      child: MaterialApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  const prompt = UpdateCheckPrompt(child: SizedBox());

  for (final (answer, expected) in [('Yes', true), ('No', false)]) {
    testWidgets('the first-launch answer $answer is stored', (tester) async {
      final updater = _FakeUpdater();
      await _pump(tester, updater, prompt);

      await tester.tap(find.text(answer));
      await tester.pumpAndSettle();

      expect(updater.automatic, expected);
    });
  }

  testWidgets('no question once answered or without an updater', (
    tester,
  ) async {
    for (final updater in [
      _FakeUpdater(automatic: false),
      _FakeUpdater(available: false),
    ]) {
      await _pump(tester, updater, prompt);

      expect(find.text('Check for updates daily?'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the dialog toggles both switches and checks now', (
    tester,
  ) async {
    final updater = _FakeUpdater(automatic: true);
    await _pump(tester, updater, const UpdatesDialog());

    await tester.tap(find.text('Check for updates daily'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Include beta versions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Check now'));

    expect(updater.automatic, isFalse);
    expect(updater.beta, isTrue);
    expect(updater.checks, 1);
  });
}
