import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

import '../support/a11y.dart';
import '../support/fake_task_manager.dart';

void main() {
  testScreenAccessibility('tasks', (tester, theme) async {
    final harness = TaskHarness();
    harness.tasks.runsByJob['a'] = [fakeRun('r1')];
    await harness.pump(tester, theme: theme);
    await harness.emitSnapshot(
      tester,
      jobs: [
        fakeJob('a', name: 'Nightly export', kind: JobKind.export),
        fakeJob('b', name: 'Cleanup', connectionId: 'c1', enabled: false),
      ],
    );
    await tester.tap(find.byKey(const Key('job-a')));
    await tester.pumpAndSettle();
  });
}
