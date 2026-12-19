import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/features/rbac/domain/rbac_models.dart';

import '../../support/builder_golden_comparator.dart';
import '../../support/fake_rbac_repository.dart';
import '../../support/rbac_harness.dart';

const _alice = PrincipalRef(name: 'alice');

FakeRbacRepository _repo({
  List<RbacWarning> warnings = const [],
}) => FakeRbacRepository()
  ..principals = [
    fakePrincipal(
      'alice',
      attributes: const [
        PrincipalAttribute('login', 'true'),
        PrincipalAttribute('connection_limit', '20'),
      ],
    ),
    fakePrincipal('analyst', kind: PrincipalKind.role),
    fakePrincipal('app_writer', kind: PrincipalKind.role),
    fakePrincipal('bob'),
    fakePrincipal('pg_monitor', kind: PrincipalKind.role, builtIn: true),
    fakePrincipal('pg_read_all_data', kind: PrincipalKind.role, builtIn: true),
  ]
  ..memberships = {
    _alice: [const Membership(role: PrincipalRef(name: 'analyst'))],
  }
  ..grants = {
    _alice: [
      const Grant(
        grantee: _alice,
        object: GrantObject(GrantObjectKind.schema, ['public']),
        privileges: ['USAGE'],
      ),
      const Grant(
        grantee: _alice,
        object: GrantObject(GrantObjectKind.table, ['public', 'orders']),
        privileges: ['SELECT', 'INSERT'],
        grantOption: true,
      ),
      const Grant(
        grantee: _alice,
        object: GrantObject(GrantObjectKind.table, ['public', 'invoices']),
        privileges: ['SELECT'],
        inheritedFrom: PrincipalRef(name: 'analyst'),
      ),
    ],
  }
  ..nextPreview = RbacPreview(
    token: 't',
    script: 'GRANT SELECT, INSERT ON public.orders TO alice WITH GRANT OPTION;',
    warnings: warnings,
  );

ThemeData _theme(Brightness b) => ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(seedColor: Colors.indigo, brightness: b),
);

Future<void> _golden(String name) => expectLater(
  find.byType(MaterialApp),
  matchesGoldenFile('goldens/$name.png'),
);

void main() {
  for (final brightness in Brightness.values) {
    final mode = brightness.name;

    testWidgets(
      'list with built-ins group and detail with inherited grants ($mode)',
      (tester) async {
        useBuilderGoldenComparator();
        await pumpRbac(tester, _repo(), theme: _theme(brightness));
        await tester.tap(find.byKey(const Key('rbac-builtins-header')));
        await tester.tap(find.byKey(const Key('rbac-row-alice')));
        await tester.pumpAndSettle();
        await _golden('rbac_list_detail_$mode');
      },
    );

    testWidgets('editor with preview and warnings ($mode)', (tester) async {
      useBuilderGoldenComparator();
      final repo = _repo(
        warnings: const [
          RbacWarning(
            RbacWarningKind.selfLockout,
            'This may remove the access of the login you are connected as.',
          ),
          RbacWarning(RbacWarningKind.production, 'Production connection.'),
        ],
      );
      await pumpRbac(tester, repo, production: true, theme: _theme(brightness));
      await tester.tap(find.byKey(const Key('rbac-row-alice')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-action-Grant privileges')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('rbac-object-path')),
        'public/orders',
      );
      await tester.enterText(
        find.byKey(const Key('rbac-privileges')),
        'SELECT, INSERT',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('rbac-preview')));
      await tester.pumpAndSettle();
      await _golden('rbac_editor_preview_$mode');
    });

    testWidgets('production confirmation dialog ($mode)', (tester) async {
      useBuilderGoldenComparator();
      final repo = _repo(
        warnings: const [
          RbacWarning(RbacWarningKind.production, 'Production connection.'),
        ],
      );
      await pumpRbac(tester, repo, production: true, theme: _theme(brightness));
      await tester.tap(find.byKey(const Key('rbac-row-alice')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-action-Drop')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-preview')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-apply')));
      await tester.pumpAndSettle();
      await _golden('rbac_production_confirm_$mode');
    });
  }
}
