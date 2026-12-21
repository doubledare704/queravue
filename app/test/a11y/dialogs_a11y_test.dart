import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/features/crash_reports/presentation/crash_report_prompt.dart';
import 'package:queravue/features/crash_reports/application/crash_report_store.dart';
import 'package:queravue/features/keybindings/application/keybindings_controller.dart';
import 'package:queravue/features/keybindings/presentation/keybindings_dialog.dart';

import '../support/a11y.dart';
import '../support/fake_keybindings.dart';

void main() {
  testScreenAccessibility('crash report dialog', (tester, theme) async {
    useWindow(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [unseenCrashReportsProvider.overrideWithValue(const [])],
        child: MaterialApp(
          theme: theme,
          home: dialogLauncher((_) => const CrashReportDialog()),
        ),
      ),
    );
    await openDialog(tester);
  });

  testScreenAccessibility('keyboard shortcuts dialog', (tester, theme) async {
    useWindow(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [keybindingsProvider.overrideWith(FakeKeybindings.new)],
        child: MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () => showKeybindingsDialog(context, ref),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await openDialog(tester);
  });
}
