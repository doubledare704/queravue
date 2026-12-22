import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/a11y.dart';
import '../support/fake_rbac_repository.dart';
import '../support/rbac_harness.dart';

void main() {
  testScreenAccessibility('users and roles', (tester, theme) async {
    await pumpRbac(
      tester,
      FakeRbacRepository()..principals = [fakePrincipal('app_user')],
      theme: theme,
      size: const Size(1280, 800),
    );
    await tester.tap(find.byKey(const Key('rbac-row-app_user')));
    await tester.pumpAndSettle();
  });
}
