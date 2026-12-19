import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/rbac/application/change_controller.dart';
import 'package:queravue/features/rbac/application/principal_detail_controller.dart';
import 'package:queravue/features/rbac/application/principals_controller.dart';
import 'package:queravue/features/rbac/application/rbac_providers.dart';
import 'package:queravue/features/rbac/data/rbac_repository.dart';
import 'package:queravue/features/rbac/domain/rbac_models.dart';

import '../../support/fake_rbac_repository.dart';

const _c = 'c1';
const _secret = 'hunter2-canary';

ProviderContainer _container(FakeRbacRepository repo) {
  final c = ProviderContainer(
    overrides: [
      rbacRepositoryProvider.overrideWithValue(repo),
      rbacSessionIdProvider(_c).overrideWithValue('s1'),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

const _create = CreatePrincipal(
  ref: PrincipalRef(name: 'bob'),
  kind: PrincipalKind.user,
  password: _secret,
);

void main() {
  late FakeRbacRepository repo;
  late ProviderContainer c;

  setUp(() {
    repo = FakeRbacRepository()
      ..principals = [
        for (var i = 0; i < 1200; i++) fakePrincipal('user$i'),
        fakePrincipal('pg_monitor', kind: PrincipalKind.role, builtIn: true),
      ];
    c = _container(repo);
    c.listen(principalsControllerProvider(_c), (_, _) {});
    c.listen(principalDetailControllerProvider(_c), (_, _) {});
    c.listen(changeControllerProvider(_c), (_, _) {});
  });

  PrincipalsController list() =>
      c.read(principalsControllerProvider(_c).notifier);
  ChangeController change() => c.read(changeControllerProvider(_c).notifier);
  ChangeState changeState() => c.read(changeControllerProvider(_c));

  group('principals list', () {
    test('loads 500, then pages with the token on loadMore', () async {
      await list().load();
      var s = c.read(principalsControllerProvider(_c));
      expect(s.items, hasLength(500));
      expect(s.hasMore, isTrue);
      await list().loadMore();
      await list().loadMore();
      s = c.read(principalsControllerProvider(_c));
      expect(s.items, hasLength(1201));
      expect(s.hasMore, isFalse);
      expect(repo.listCalls.map((e) => e.pageToken), ['', '500', '1000']);
      await list().loadMore();
      expect(repo.listCalls, hasLength(3));
    });

    test('built-ins are grouped apart and the kind filter applies', () async {
      repo.principals = [
        fakePrincipal('a'),
        fakePrincipal('r', kind: PrincipalKind.role),
        fakePrincipal('pg_x', kind: PrincipalKind.role, builtIn: true),
      ];
      await list().load();
      var s = c.read(principalsControllerProvider(_c));
      expect(s.regular.map((p) => p.ref.name), ['a', 'r']);
      expect(s.builtIns.map((p) => p.ref.name), ['pg_x']);
      list().setKind(PrincipalKind.role);
      s = c.read(principalsControllerProvider(_c));
      expect(s.regular.map((p) => p.ref.name), ['r']);
    });

    testWidgets('search is debounced and restarts from the first page', (
      tester,
    ) async {
      list()
        ..setSearch('u')
        ..setSearch('us')
        ..setSearch('user1');
      await tester.pump(PrincipalsController.searchDebounce * 2);
      expect(repo.listCalls.map((e) => e.search), ['user1']);
      expect(repo.listCalls.single.pageToken, '');
    });

    test('identity fields come from the data, not the engine', () async {
      await list().load();
      expect(c.read(principalsControllerProvider(_c)).hasHost, isFalse);
      repo.principals = [fakePrincipal('root', host: 'localhost')];
      await list().refresh();
      expect(c.read(principalsControllerProvider(_c)).hasHost, isTrue);
    });

    test('a failure is kept with its hint', () async {
      repo.listFailure = const RbacFailure(
        RbacFailureKind.permissionDenied,
        'no',
        hint: 'pg_read_all_data',
      );
      await list().load();
      final s = c.read(principalsControllerProvider(_c));
      expect(s.failure!.hint, 'pg_read_all_data');
      expect(s.items, isEmpty);
    });
  });

  group('principal detail', () {
    test(
      'loads describe and grants, grouped by kind with inherited-from',
      () async {
        const ref = PrincipalRef(name: 'user1');
        repo
          ..grants = {
            ref: [
              Grant(
                grantee: ref,
                object: const GrantObject(GrantObjectKind.table, ['t']),
                privileges: const ['SELECT'],
                inheritedFrom: const PrincipalRef(name: 'readers'),
              ),
              const Grant(
                grantee: ref,
                object: GrantObject(GrantObjectKind.schema, ['public']),
                privileges: ['USAGE'],
              ),
            ],
          }
          ..memberships = {
            ref: [const Membership(role: PrincipalRef(name: 'readers'))],
          };
        await c
            .read(principalDetailControllerProvider(_c).notifier)
            .select(ref);
        final s = c.read(principalDetailControllerProvider(_c));
        expect(s.detail!.memberships.single.role.name, 'readers');
        expect(s.grantsByKind.keys, [
          GrantObjectKind.table,
          GrantObjectKind.schema,
        ]);
        expect(
          s.grantsByKind[GrantObjectKind.table]!.single.inheritedFrom!.name,
          'readers',
        );
      },
    );

    test('pages grants with loadMoreGrants', () async {
      const ref = PrincipalRef(name: 'user1');
      repo.grants = {
        ref: [
          for (var i = 0; i < 600; i++)
            Grant(
              grantee: ref,
              object: GrantObject(GrantObjectKind.table, ['t$i']),
              privileges: const ['SELECT'],
            ),
        ],
      };
      final detail = c.read(principalDetailControllerProvider(_c).notifier);
      await detail.select(ref);
      expect(
        c.read(principalDetailControllerProvider(_c)).grants,
        hasLength(500),
      );
      await detail.loadMoreGrants();
      expect(
        c.read(principalDetailControllerProvider(_c)).grants,
        hasLength(600),
      );
    });
  });

  group('preview and apply', () {
    test('apply is unavailable until a preview exists', () async {
      expect(changeState().canApply, isFalse);
      final outcome = await change().apply(_create);
      expect(outcome, isA<ApplyFailed>());
      expect(repo.applies, isEmpty);
      await change().preview(_create);
      expect(changeState().canApply, isTrue);
      change().invalidatePreview();
      expect(changeState().canApply, isFalse);
    });

    test('apply sends the preview token and the same change', () async {
      await change().preview(_create);
      final outcome = await change().apply(_create);
      expect(outcome, isA<Applied>());
      expect(repo.applies.single.token, 'tok-1');
      expect(repo.applies.single.change, same(_create));
      expect(changeState().preview, isNull);
    });

    test('success refreshes the list and the detail', () async {
      await list().load();
      await c
          .read(principalDetailControllerProvider(_c).notifier)
          .select(const PrincipalRef(name: 'user1'));
      final before = repo.listCalls.length;
      await change().preview(_create);
      await change().apply(_create);
      expect(repo.listCalls.length, before + 1);
    });

    test(
      'production: CONFIRMATION_REQUIRED, then confirmed=true goes out',
      () async {
        repo.applyFailures.add(
          const RbacFailure(RbacFailureKind.confirmationRequired, 'prod'),
        );
        await change().preview(_create);
        expect(await change().apply(_create), isA<NeedsConfirmation>());
        expect(changeState().canApply, isTrue);
        expect(await change().apply(_create, confirmed: true), isA<Applied>());
        expect(repo.applies.map((a) => a.confirmed), [false, true]);
      },
    );

    test('self-lockout: confirmed_self_lockout is sent on the retry', () async {
      repo.applyFailures.add(
        const RbacFailure(
          RbacFailureKind.selfLockoutConfirmationRequired,
          'lock',
        ),
      );
      await change().preview(_create);
      expect(
        await change().apply(_create),
        isA<NeedsSelfLockoutConfirmation>(),
      );
      await change().apply(_create, confirmedSelfLockout: true);
      expect(repo.applies.last.lockout, isTrue);
    });

    test('PREVIEW_STALE re-previews with a new token and says so', () async {
      repo.applyFailures.add(
        const RbacFailure(RbacFailureKind.previewStale, 'changed'),
      );
      await change().preview(_create);
      expect(await change().apply(_create), isA<PreviewWentStale>());
      expect(repo.previews, hasLength(2));
      expect(changeState().staleNotice, isTrue);
      expect(changeState().preview!.token, 'tok-2');
      await change().apply(_create);
      expect(repo.applies.last.token, 'tok-2');
    });

    test('BUILT_IN on preview is kept as the failure', () async {
      repo.previewFailure = const RbacFailure(
        RbacFailureKind.builtIn,
        'pg_monitor is built in',
      );
      expect(await change().preview(_create), isFalse);
      expect(changeState().failure!.kind, RbacFailureKind.builtIn);
      expect(changeState().canApply, isFalse);
    });

    test('PERMISSION_DENIED keeps the hint', () async {
      repo.applyFailures.add(
        const RbacFailure(
          RbacFailureKind.permissionDenied,
          'denied',
          hint: 'CREATEROLE',
        ),
      );
      await change().preview(_create);
      final outcome = await change().apply(_create) as ApplyFailed;
      expect(outcome.failure.hint, 'CREATEROLE');
      expect(changeState().failure!.hint, 'CREATEROLE');
    });

    test('UNSUPPORTED switches the connection to read-only', () async {
      expect(c.read(rbacReadOnlyProvider(_c)), isFalse);
      repo.previewFailure = const RbacFailure(
        RbacFailureKind.unsupported,
        'read-only server',
      );
      await change().preview(_create);
      expect(c.read(rbacReadOnlyProvider(_c)), isTrue);
    });
  });

  group('passwords', () {
    test('never appear in provider state after any step', () async {
      void expectClean() {
        for (final text in [
          c.read(principalsControllerProvider(_c)).toString(),
          changeState().toString(),
          changeState().preview?.script ?? '',
        ]) {
          expect(text, isNot(contains(_secret)));
        }
        final s = changeState();
        expect(s.preview?.script, isNot(contains(_secret)));
        expect(s.failure?.message ?? '', isNot(contains(_secret)));
      }

      expectClean();
      await change().preview(_create);
      expectClean();
      repo.applyFailures.add(
        const RbacFailure(RbacFailureKind.confirmationRequired, 'prod'),
      );
      await change().apply(_create);
      expectClean();
      await change().apply(_create, confirmed: true);
      expectClean();
    });
  });
}
