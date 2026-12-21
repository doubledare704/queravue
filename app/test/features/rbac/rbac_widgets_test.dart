import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/command_palette/application/builtin_actions.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/rbac/application/principal_detail_controller.dart';
import 'package:queravue/features/rbac/application/principals_controller.dart';
import 'package:queravue/features/rbac/application/rbac_providers.dart';
import 'package:queravue/features/rbac/domain/rbac_models.dart';

import '../../support/fake_rbac_repository.dart';
import '../../support/rbac_harness.dart';

FakeRbacRepository _repoWith(int users) => FakeRbacRepository()
  ..principals = [
    for (var i = 0; i < users; i++)
      fakePrincipal('user${i.toString().padLeft(4, '0')}'),
    fakePrincipal('pg_monitor', kind: PrincipalKind.role, builtIn: true),
  ];

Future<void> _openEditor(WidgetTester tester, String buttonKey) async {
  await tester.tap(find.byKey(Key(buttonKey)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('5,000 principals: only the visible rows are built', (
    tester,
  ) async {
    final repo = _repoWith(5000);
    await pumpRbac(tester, repo);
    expect(repo.listCalls, hasLength(1));
    final built = find.descendant(
      of: find.byKey(const Key('rbac-principals')),
      matching: find.byType(ListTile),
    );
    expect(built.evaluate().length, lessThan(30));
    expect(find.byKey(const Key('rbac-row-user0000')), findsOneWidget);
    expect(find.byKey(const Key('rbac-row-user0499')), findsNothing);
  });

  testWidgets('scrolling near the end loads the next page', (tester) async {
    final repo = _repoWith(1200);
    final c = await pumpRbac(tester, repo);
    await tester.drag(
      find.byKey(const Key('rbac-principals')),
      const Offset(0, -19000),
    );
    await tester.pumpAndSettle();
    expect(repo.listCalls.map((e) => e.pageToken), contains('500'));
    expect(
      c.read(principalsControllerProvider(rbacConnection)).items.length,
      greaterThan(500),
    );
  });

  testWidgets('built-ins are collapsed under a locked header', (tester) async {
    await pumpRbac(tester, _repoWith(3));
    expect(find.byKey(const Key('rbac-row-pg_monitor')), findsNothing);
    await tester.tap(find.byKey(const Key('rbac-builtins-header')));
    await tester.pump();
    expect(find.byKey(const Key('rbac-row-pg_monitor')), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsWidgets);
  });

  testWidgets('arrow keys move the selection and open the detail', (
    tester,
  ) async {
    final repo = _repoWith(3);
    final c = await pumpRbac(tester, repo);
    await tester.tap(find.byKey(const Key('rbac-row-user0000')));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    await tester.pumpAndSettle();
    expect(
      c.read(principalDetailControllerProvider(rbacConnection)).selected,
      const PrincipalRef(name: 'user0001'),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
    await tester.pumpAndSettle();
    expect(
      c.read(principalDetailControllerProvider(rbacConnection)).selected,
      const PrincipalRef(name: 'user0000'),
    );
  });

  testWidgets('a built-in principal is locked and its actions disabled', (
    tester,
  ) async {
    await pumpRbac(tester, _repoWith(1));
    await tester.tap(find.byKey(const Key('rbac-builtins-header')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('rbac-row-pg_monitor')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rbac-locked')), findsOneWidget);
    final drop = tester.widget<IconButton>(
      find.byKey(const Key('rbac-action-Drop')),
    );
    expect(drop.onPressed, isNull);
    expect(drop.tooltip, 'Drop');
  });

  testWidgets('every icon button in the tab has a tooltip', (tester) async {
    await pumpRbac(tester, _repoWith(2));
    await tester.tap(find.byKey(const Key('rbac-row-user0000')));
    await tester.pumpAndSettle();
    for (final b in tester.widgetList<IconButton>(find.byType(IconButton))) {
      expect(b.tooltip, isNotEmpty);
    }
  });

  group('editor', () {
    testWidgets('apply stays disabled until a fresh preview exists', (
      tester,
    ) async {
      final repo = _repoWith(1);
      await pumpRbac(tester, repo);
      await _openEditor(tester, 'rbac-new-user');
      bool applyEnabled() => tester
          .widget<FilledButton>(find.byKey(const Key('rbac-apply')))
          .enabled;
      expect(applyEnabled(), isFalse);

      await tester.enterText(find.byKey(const Key('rbac-name')), 'bob');
      await tester.enterText(find.byKey(const Key('rbac-password')), 'pw');
      await tester.enterText(
        find.byKey(const Key('rbac-password-confirm')),
        'px',
      );
      await tester.pump();
      expect(find.text('Passwords do not match'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(const Key('rbac-preview')))
            .enabled,
        isFalse,
      );

      await tester.enterText(
        find.byKey(const Key('rbac-password-confirm')),
        'pw',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('rbac-preview')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rbac-script')), findsOneWidget);
      expect(applyEnabled(), isTrue);

      await tester.enterText(find.byKey(const Key('rbac-name')), 'bobby');
      await tester.pump();
      expect(applyEnabled(), isFalse);
      expect(find.byKey(const Key('rbac-script')), findsNothing);
    });

    testWidgets('apply clears the password field and closes the dialog', (
      tester,
    ) async {
      final repo = _repoWith(1);
      await pumpRbac(tester, repo);
      await _openEditor(tester, 'rbac-new-user');
      await tester.enterText(find.byKey(const Key('rbac-name')), 'bob');
      await tester.enterText(find.byKey(const Key('rbac-password')), 'pw');
      await tester.enterText(
        find.byKey(const Key('rbac-password-confirm')),
        'pw',
      );
      await tester.pump();
      final field = tester.widget<TextField>(
        find.byKey(const Key('rbac-password')),
      );
      expect(field.obscureText, isTrue);
      final controller = field.controller!;
      await tester.tap(find.byKey(const Key('rbac-preview')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-apply')));
      await tester.pumpAndSettle();
      expect((repo.applies.single.change as CreatePrincipal).password, 'pw');
      expect(find.byKey(const Key('rbac-editor')), findsNothing);
      expect(controller.text, isEmpty);
    });

    testWidgets('cancel clears the password field', (tester) async {
      await pumpRbac(tester, _repoWith(1));
      await _openEditor(tester, 'rbac-new-user');
      await tester.enterText(find.byKey(const Key('rbac-password')), 'pw');
      final controller = tester
          .widget<TextField>(find.byKey(const Key('rbac-password')))
          .controller!;
      await tester.tap(find.byKey(const Key('rbac-cancel')));
      await tester.pumpAndSettle();
      expect(controller.text, isEmpty);
    });

    testWidgets('a production warning asks to type the connection name', (
      tester,
    ) async {
      final repo = _repoWith(1)
        ..nextPreview = const RbacPreview(
          token: 't',
          script: 'DROP ROLE x',
          warnings: [RbacWarning(RbacWarningKind.production, 'production')],
        );
      await pumpRbac(tester, repo, production: true);
      await tester.tap(find.byKey(const Key('rbac-row-user0000')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-action-Drop')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-preview')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-apply')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('apply-production')), findsOneWidget);
      expect(repo.applies, isEmpty);
      await tester.tap(find.byKey(const Key('apply-cancel')));
      await tester.pumpAndSettle();
      expect(repo.applies, isEmpty);
    });

    testWidgets('self-lockout needs its own explicit confirmation', (
      tester,
    ) async {
      final repo = _repoWith(1)
        ..nextPreview = const RbacPreview(
          token: 't',
          script: 'ALTER ROLE x NOLOGIN',
          warnings: [RbacWarning(RbacWarningKind.selfLockout, 'lock')],
        );
      await pumpRbac(tester, repo);
      await tester.tap(find.byKey(const Key('rbac-row-user0000')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-action-Drop')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-preview')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-apply')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rbac-lockout-dialog')), findsOneWidget);
      await tester.tap(find.byKey(const Key('rbac-lockout-confirm')));
      await tester.pumpAndSettle();
      expect(repo.applies.single.lockout, isTrue);
      expect(repo.applies.single.confirmed, isFalse);
    });

    testWidgets('UNSUPPORTED on preview switches the screens to read-only', (
      tester,
    ) async {
      final repo = _repoWith(1)
        ..previewFailure = const RbacFailure(
          RbacFailureKind.unsupported,
          'CockroachDB changes are not supported',
        );
      final c = await pumpRbac(tester, repo);
      await tester.tap(find.byKey(const Key('rbac-row-user0000')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-action-Drop')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-preview')));
      await tester.pumpAndSettle();
      expect(c.read(rbacReadOnlyProvider(rbacConnection)), isTrue);
      expect(find.byKey(const Key('rbac-read-only-note')), findsOneWidget);
      await tester.tap(find.byKey(const Key('rbac-cancel')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rbac-read-only')), findsOneWidget);
      expect(
        tester
            .widget<IconButton>(find.byKey(const Key('rbac-action-Drop')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<TextButton>(find.byKey(const Key('rbac-new-user')))
            .enabled,
        isFalse,
      );
    });

    testWidgets('PERMISSION_DENIED shows the hint', (tester) async {
      final repo = _repoWith(1)
        ..previewFailure = const RbacFailure(
          RbacFailureKind.permissionDenied,
          'permission denied',
          hint: 'CREATEROLE',
        );
      await pumpRbac(tester, repo);
      await tester.tap(find.byKey(const Key('rbac-row-user0000')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-action-Drop')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('rbac-preview')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('rbac-failure-hint')), findsOneWidget);
      expect(find.textContaining('CREATEROLE'), findsOneWidget);
    });

    testWidgets('Host and Database show only when the data carries them', (
      tester,
    ) async {
      final repo = FakeRbacRepository()
        ..principals = [fakePrincipal('root', host: 'localhost')];
      await pumpRbac(tester, repo);
      await _openEditor(tester, 'rbac-new-user');
      expect(find.byKey(const Key('rbac-host')), findsOneWidget);
      expect(find.byKey(const Key('rbac-database')), findsNothing);
    });
  });

  group('palette entries', () {
    const ids = [
      'rbac.open',
      'rbac.newUser',
      'rbac.newRole',
      'rbac.grant',
      'rbac.refresh',
    ];

    ProviderContainer container(Set<String> capabilities) {
      final c = makeRbacContainer(
        FakeRbacRepository(),
        capabilities: capabilities,
        extra: [rbacSessionIdProvider(rbacConnection).overrideWithValue('s1')],
      );
      c.read(selectedConnectionProvider.notifier).select(rbacConnection);
      return c;
    }

    test('are enabled with user_manager', () {
      final c = container({'user_manager'});
      final actions = c.read(builtinActionsProvider);
      for (final id in ['rbac.open', 'rbac.newUser', 'rbac.newRole']) {
        expect(
          actions.singleWhere((a) => a.id == id).enabledWhen!(c.read),
          isTrue,
          reason: id,
        );
      }
    });

    test('are all disabled and hidden without it', () {
      final c = container({'connect'});
      final actions = c.read(builtinActionsProvider);
      for (final id in ids) {
        final action = actions.singleWhere((a) => a.id == id);
        expect(action.hideWhenDisabled, isTrue, reason: id);
        expect(action.enabledWhen!(c.read), isFalse, reason: id);
      }
    });

    test('the open action has a chord', () {
      final c = container({'user_manager'});
      final open = c
          .read(builtinActionsProvider)
          .singleWhere((a) => a.id == 'rbac.open');
      expect(open.defaultChord, isNotNull);
    });
  });
}
