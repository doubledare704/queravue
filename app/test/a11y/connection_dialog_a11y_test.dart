import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/features/connections/application/connection_form_controller.dart';
import 'package:queravue/features/connections/presentation/connection_dialog.dart';

import '../support/a11y.dart';
import '../support/fake_connections_repository.dart';
import '../support/providers.dart';

void main() {
  testScreenAccessibility('connection dialog', (tester, theme) async {
    useWindow(tester);
    final repo = FakeConnectionsRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: fakeCoreOverrides(repo),
        child: MaterialApp(
          theme: theme,
          home: dialogLauncher(
            (_) => ConnectionDialog(
              args: ConnectionFormArgs(engines: repo.engines),
            ),
          ),
        ),
      ),
    );
    await openDialog(tester);
  });
}
