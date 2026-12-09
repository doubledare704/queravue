// Gate 1 of the Iteration 16 exit test; driven by `make test-e2e-compare`.
// Compares and syncs two scratch databases (PostgreSQL, then MongoDB) through
// the app's Compare controllers, including the production-flagged variant.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/features/compare/application/compare_controller.dart';
import 'package:queravue/features/compare/application/data_compare_controller.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';
import 'package:queravue/features/connections/domain/models.dart';

import 'support/iter16_e2e.dart';

class _Expect {
  _Expect(Map<String, dynamic> json)
    : schemaChanges = json['schemaChanges'] as int,
      onlySource = json['onlySource'] as int,
      onlyTarget = json['onlyTarget'] as int,
      changed = json['changed'] as int;

  final int schemaChanges;
  final int onlySource;
  final int onlyTarget;
  final int changed;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'schema and data compare, apply and re-diff; production apply is refused',
    timeout: const Timeout(Duration(minutes: 25)),
    (tester) async {
      final expected = (jsonDecode(requiredEnv('QV_E2E_EXPECT')) as Map).map(
        (k, v) => MapEntry(k as String, _Expect(v as Map<String, dynamic>)),
      );
      final container = await bootApp(tester);
      const pgPort = '5432';

      Future<void> flow(
        String engine,
        ConnectionProfile source,
        ConnectionProfile target,
        ConnectionProfile productionTarget,
        CompareSideRef Function(ConnectionProfile, String) side,
        String sourceDb,
        String targetDb,
      ) async {
        final want = expected[engine]!;
        final src = side(source, sourceDb);

        Future<CompareController> schemaRun(
          String tab,
          ConnectionProfile to,
        ) async {
          final c = container.read(compareControllerProvider(tab).notifier);
          container.listen(compareControllerProvider(tab), (_, _) {});
          c.setSource(src);
          c.setTarget(side(to, targetDb));
          await real(tester, c.run);
          final state = container.read(compareControllerProvider(tab));
          expect(state.phase, DiffPhase.ready, reason: '${state.error}');
          return c;
        }

        // Production variant, schema: refused without confirmation, nothing changed.
        var tab = 'prod-schema-$engine';
        var c = await schemaRun(tab, productionTarget);
        var state = container.read(compareControllerProvider(tab));
        expect(
          state.changes.length,
          want.schemaChanges,
          reason: state.changes.map((x) => x.summary).join('; '),
        );
        // Only safe changes, so production is the one reason to ask for confirmation.
        for (final change in state.changes) {
          if (change.risk == ChangeRisk.safe) c.toggle(change.id);
        }
        await real(tester, c.buildPreview);
        state = container.read(compareControllerProvider(tab));
        expect(state.preview?.statements, isNotEmpty, reason: '${state.error}');
        expect(state.unacknowledgedBreaks, isEmpty);
        await real(tester, () => c.apply(confirmed: false));
        state = container.read(compareControllerProvider(tab));
        expect(state.outcome, isNull);
        expect(
          state.error,
          contains('production'),
          reason: 'the production guard must refuse the apply',
        );
        await handshake(tester, tab);

        // Schema: apply the migration to the target, the re-diff is empty.
        tab = 'schema-$engine';
        c = await schemaRun(tab, target);
        c.selectAllVisible();
        await real(tester, c.buildPreview);
        for (final id
            in container
                .read(compareControllerProvider(tab))
                .unacknowledgedBreaks) {
          c.acknowledge(id, value: true);
        }
        await real(tester, () => c.apply(confirmed: true));
        state = container.read(compareControllerProvider(tab));
        expect(state.error, isNull);
        expect(
          state.outcome?.complete,
          isTrue,
          reason: '${state.outcome?.error}',
        );
        expect(state.changes, isEmpty, reason: 'schema re-diff after apply');
        expect(state.zeroDifferenceProof, isTrue);

        Future<DataCompareController> dataRun(
          String tab,
          ConnectionProfile to, {
          required bool includeDeletes,
        }) async {
          final base = container.read(compareControllerProvider(tab).notifier);
          container.listen(compareControllerProvider(tab), (_, _) {});
          base.setSource(src);
          base.setTarget(side(to, targetDb));
          final d = container.read(dataCompareControllerProvider(tab).notifier);
          container.listen(dataCompareControllerProvider(tab), (_, _) {});
          await real(tester, d.proposePairs);
          var s = container.read(dataCompareControllerProvider(tab));
          expect(s.pairs, isNotEmpty, reason: '${s.error} ${s.refused}');
          await real(tester, d.startDataDiff);
          s = container.read(dataCompareControllerProvider(tab));
          expect(s.phase, DiffPhase.ready, reason: '${s.error}');
          final counts = s.pairCounts.values;
          expect(
            counts.fold<int>(0, (a, x) => a + x.onlySource),
            want.onlySource,
          );
          expect(
            counts.fold<int>(0, (a, x) => a + x.onlyTarget),
            want.onlyTarget,
          );
          expect(counts.fold<int>(0, (a, x) => a + x.changed), want.changed);
          d.setIncludeDeletes(includeDeletes);
          return d;
        }

        // Production variant, data.
        tab = 'prod-data-$engine';
        var d = await dataRun(tab, productionTarget, includeDeletes: false);
        await real(tester, () => d.applySync(dryRun: false, confirmed: false));
        var ds = container.read(dataCompareControllerProvider(tab));
        expect(ds.applyOutcome, isNull);
        expect(
          ds.error,
          contains('production'),
          reason: 'the production guard must refuse the apply',
        );
        await handshake(tester, tab);

        // Data: 500 / 300 / 700, apply with deletes, the re-diff is empty.
        tab = 'data-$engine';
        d = await dataRun(tab, target, includeDeletes: true);
        await real(tester, () => d.applySync(dryRun: false, confirmed: true));
        ds = container.read(dataCompareControllerProvider(tab));
        expect(ds.error, isNull);
        expect(ds.applyOutcome?.inserted, want.onlySource);
        expect(ds.applyOutcome?.deleted, want.onlyTarget);
        expect(ds.applyOutcome?.updated, want.changed);
        expect(ds.applyOutcome?.conflicts, 0);
        await real(tester, d.reDiffAfterApply);
        ds = container.read(dataCompareControllerProvider(tab));
        expect(ds.zeroDifferenceProof, isTrue, reason: '${ds.error}');
      }

      CompareSideRef pgSide(ConnectionProfile p, String db) =>
          CompareSideRef(connectionId: p.id);
      CompareSideRef mongoSide(ConnectionProfile p, String db) =>
          CompareSideRef(connectionId: p.id, database: db);

      final pgSource = await createPostgres(
        tester,
        container,
        'e2e pg source',
        'qv_cmp_src',
        port: pgPort,
      );
      final pgTarget = await createPostgres(
        tester,
        container,
        'e2e pg target',
        'qv_cmp_tgt',
        port: pgPort,
      );
      final pgProd = await createPostgres(
        tester,
        container,
        'e2e pg target PROD',
        'qv_cmp_tgt',
        port: pgPort,
        production: true,
      );
      await flow(
        'postgres',
        pgSource,
        pgTarget,
        pgProd,
        pgSide,
        'qv_cmp_src',
        'qv_cmp_tgt',
      );

      final mSource = await createMongo(
        tester,
        container,
        'e2e mongo source',
        'qv_cmp_src',
      );
      final mTarget = await createMongo(
        tester,
        container,
        'e2e mongo target',
        'qv_cmp_tgt',
      );
      final mProd = await createMongo(
        tester,
        container,
        'e2e mongo target PROD',
        'qv_cmp_tgt',
        production: true,
      );
      await flow(
        'mongodb',
        mSource,
        mTarget,
        mProd,
        mongoSide,
        'qv_cmp_src',
        'qv_cmp_tgt',
      );
    },
  );
}
