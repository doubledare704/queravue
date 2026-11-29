import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import 'package:queravue/features/mock_data/application/mock_data_controller.dart';
import 'package:queravue/features/mock_data/data/mock_data_repository.dart';
import 'package:queravue/features/mock_data/domain/mock_models.dart';

import 'fake_mock_data.dart';

const _debounce = Duration(milliseconds: 20);

MockDataBinding _binding({bool collections = false}) => (
  phase: MockPhase.loading,
  connectionId: 'conn',
  sessionId: 'session',
  collections: collections,
  initialTargets: [tableOf('customers'), tableOf('orders')],
);

Future<void> _pastDebounce() =>
    Future<void>.delayed(_debounce + const Duration(milliseconds: 40));

void main() {
  late FakeMockDataRepository repository;
  late ProviderContainer container;
  late MockDataController controller;
  var seeds = 100;
  MockDataState state() => container.read(mockDataControllerProvider('tab'));

  Future<void> start({
    bool production = false,
    MockSuggestion? suggestion,
  }) async {
    repository = FakeMockDataRepository();
    if (suggestion != null) repository.suggestion = suggestion;
    container = ProviderContainer.test(
      overrides: [
        mockDataRepositoryProvider.overrideWithValue(repository),
        mockDataBindingProvider('tab').overrideWithValue(_binding()),
        mockProductionProvider('conn').overrideWithValue(production),
        mockPreviewDebounceProvider.overrideWithValue(_debounce),
        mockSeedSourceProvider.overrideWithValue(() => Int64(seeds++)),
      ],
    );
    container.listen(mockDataControllerProvider('tab'), (_, _) {});
    controller = container.read(mockDataControllerProvider('tab').notifier);
    await pumpEventQueue();
  }

  group('loading', () {
    test('suggests for the tab targets and previews the result', () async {
      await start();

      expect(state().phase, MockPhase.ready);
      expect(repository.suggested.single, [
        tableOf('customers'),
        tableOf('orders'),
      ]);
      expect(state().spec.targets.map((t) => targetName(t.target)), [
        'customers',
        'orders',
      ]);
      expect(state().fakerKinds, fakerKinds);
      expect(state().selectedKey, 't:.public.customers');
      expect(repository.previewed, hasLength(1));
      expect(state().previews.keys, contains('t:.public.orders'));
    });

    test('keeps what the user edited when targets are added', () async {
      await start();
      controller.setRows('t:.public.customers', 42);
      await _pastDebounce();

      await controller.addTargets([tableOf('items')]);

      expect(repository.suggested.last, hasLength(3));
      expect(state().spec.targets.first.rows, Int64(42));
    });

    test('reports a failed suggestion', () async {
      repository = FakeMockDataRepository()
        ..suggestFailure = const MockFailure(
          MockErrorKind.MOCK_ERROR_KIND_UNSUPPORTED,
          'no loader',
        );
      container = ProviderContainer.test(
        overrides: [
          mockDataRepositoryProvider.overrideWithValue(repository),
          mockDataBindingProvider('tab').overrideWithValue(_binding()),
        ],
      );
      container.listen(mockDataControllerProvider('tab'), (_, _) {});
      container.read(mockDataControllerProvider('tab'));
      await pumpEventQueue();

      expect(state().phase, MockPhase.failed);
      expect(state().error, 'no loader');
    });
  });

  group('editing', () {
    test('rule edits are previewed once after the debounce', () async {
      await start();
      repository.previewed.clear();

      controller
        ..selectTarget('t:.public.customers')
        ..updateRule(1, fakerRule('name', 'city'))
        ..updateRule(1, fakerRule('name', 'word'))
        ..updateRule(1, fakerRule('name', 'uuid'));
      expect(repository.previewed, isEmpty);
      await _pastDebounce();

      expect(repository.previewed, hasLength(1));
      expect(
        repository.previewed.single.targets.first.rules[1].faker.kind,
        'uuid',
      );
    });

    test('a stale preview does not replace a newer one', () async {
      await start();
      final gate = Completer<void>();
      repository.previewGate = gate.future;
      controller.setSeed(Int64(1));
      await _pastDebounce();
      expect(state().previewing, isTrue);

      repository.previewGate = null;
      controller.setSeed(Int64(2));
      await _pastDebounce();
      gate.complete();
      await pumpEventQueue();

      expect(
        state().previews['t:.public.customers']!.rows.first.first,
        'seed2-0',
      );
      expect(state().previewing, isFalse);
    });

    test(
      'a failed preview is shown and cleared by the next good one',
      () async {
        await start();
        repository.previewFailure = const MockFailure(
          MockErrorKind.MOCK_ERROR_KIND_PARSE,
          'bad range',
        );
        await controller.refreshPreview();
        expect(state().previewFailure?.message, 'bad range');

        repository.previewFailure = null;
        await controller.refreshPreview();
        expect(state().previewFailure, isNull);
      },
    );

    test('new seed replaces the seed and previews again', () async {
      await start();
      final before = state().spec.seed;
      repository.previewed.clear();

      controller.newSeed();
      await _pastDebounce();

      expect(state().spec.seed, isNot(before));
      expect(repository.previewed.single.seed, state().spec.seed);
    });

    test('removing a target drops it from the run', () async {
      await start();
      controller.removeTarget('t:.public.orders');

      expect(state().spec.targets.map((t) => targetName(t.target)), [
        'customers',
      ]);
    });
  });

  group('adding targets', () {
    MockSuggestion suggestionOf(List<pb.MockTarget> targets) => MockSuggestion(
      spec: pb.MockSpec(seed: Int64(5), targets: targets),
      cycles: const [],
      fakerKinds: fakerKinds,
      warnings: const [],
    );

    pb.MockColumnRule existingRowsKey() =>
        foreignKeyRule('customer_id', 'customers')
          ..foreignKey.fromExistingRows = true;

    test(
      'a parent added later replaces a key read from existing rows',
      () async {
        await start(
          suggestion: suggestionOf([
            tableTarget_('orders', [existingRowsKey()]),
          ]),
        );
        expect(
          state().spec.targets.single.rules.single.foreignKey.fromExistingRows,
          isTrue,
        );
        repository.suggestion = suggestionOf([
          tableTarget_('customers', [sequenceRule('id')]),
          tableTarget_('orders', [foreignKeyRule('customer_id', 'customers')]),
        ]);

        await controller.addTargets([tableOf('customers')]);

        final orders = state().spec.targets.firstWhere(
          (t) => targetName(t.target) == 'orders',
        );
        expect(orders.rules.single.foreignKey.fromExistingRows, isFalse);
        expect(state().spec.targets.map((t) => targetName(t.target)), [
          'customers',
          'orders',
        ]);
      },
    );

    test('a skipped key that became referenced takes its generator', () async {
      await start(
        suggestion: suggestionOf([
          tableTarget_('customers', [
            pb.MockColumnRule(columnOrPath: 'id', skip: pb.SkipRule()),
            fakerRule('name', 'name'),
          ]),
        ]),
      );
      repository.suggestion = suggestionOf([
        tableTarget_('customers', [
          sequenceRule('id'),
          fakerRule('name', 'name'),
        ]),
        tableTarget_('orders', [foreignKeyRule('customer_id', 'customers')]),
      ]);
      controller
        ..selectTarget('t:.public.customers')
        ..updateRule(1, fakerRule('name', 'city'));

      await controller.addTargets([tableOf('orders')]);

      final customers = state().spec.targets.firstWhere(
        (t) => targetName(t.target) == 'customers',
      );
      expect(customers.rules[0].hasSequence(), isTrue);
      expect(customers.rules[1].faker.kind, 'city', reason: 'edits stay');
    });

    test('a failed suggestion keeps the edited spec and says why', () async {
      await start();
      controller.setRows('t:.public.customers', 42);
      repository.suggestFailure = const MockFailure(
        MockErrorKind.MOCK_ERROR_KIND_NETWORK,
        'connection lost',
      );

      await controller.addTargets([tableOf('items')]);

      expect(state().phase, MockPhase.ready);
      expect(state().notice, 'connection lost');
      expect(state().spec.targets.first.rows, Int64(42));

      controller.dismissNotice();
      expect(state().notice, isNull);
    });

    test('adding while a run is going is ignored', () async {
      await start();
      final running = controller.run(confirm: (_) async => true);
      await pumpEventQueue();
      repository.suggested.clear();

      await controller.addTargets([tableOf('items')]);

      expect(repository.suggested, isEmpty);
      repository.lastRun.add(const MockSummaryEvent(0, 0, []));
      await repository.lastRun.close();
      await running;
    });
  });

  group('selection', () {
    test(
      'removing the selected target selects the next and resets the rule',
      () async {
        await start();
        controller
          ..selectTarget('t:.public.customers')
          ..selectRule(2)
          ..removeTarget('t:.public.customers');

        expect(state().selectedKey, 't:.public.orders');
        expect(state().selectedRule, 0);
      },
    );

    test('removing the last target clears the selection', () async {
      await start();
      controller
        ..removeTarget('t:.public.customers')
        ..removeTarget('t:.public.orders');

      expect(state().selectedKey, isNull);
      expect(state().spec.targets, isEmpty);
    });

    test('opening an empty spec clears the selection', () async {
      await start();

      await controller.loadSpec(pb.MockSpec(seed: Int64(3)));

      expect(state().selectedKey, isNull);
    });

    test('a spec for the other kind of target is refused', () async {
      await start();
      final before = state().spec.deepCopy();

      await controller.loadSpec(
        pb.MockSpec(targets: [collectionTarget_('events', [])]),
      );

      expect(state().notice, contains('collections'));
      expect(state().spec, before);
    });
  });

  group('one call at a time', () {
    test('a run waits for the preview on the wire', () async {
      await start();
      final gate = Completer<void>();
      repository
        ..previewGate = gate.future
        ..calls.clear();
      controller.setSeed(Int64(1));
      await _pastDebounce();
      expect(repository.calls, ['preview-start']);

      final running = controller.run(confirm: (_) async => true);
      await pumpEventQueue();
      expect(repository.calls, ['preview-start'], reason: 'no run yet');

      gate.complete();
      await pumpEventQueue();
      expect(repository.calls, ['preview-start', 'preview-end', 'run']);

      repository.lastRun.add(const MockSummaryEvent(0, 0, []));
      await repository.lastRun.close();
      await running;
      expect(state().previewing, isFalse);
    });

    test('a newer preview starts after the older one ends', () async {
      await start();
      final gate = Completer<void>();
      repository
        ..previewGate = gate.future
        ..calls.clear();
      controller.setSeed(Int64(1));
      await _pastDebounce();
      repository.previewGate = null;
      controller.setSeed(Int64(2));
      await _pastDebounce();

      expect(repository.calls, ['preview-start']);
      gate.complete();
      await pumpEventQueue();

      expect(repository.calls, [
        'preview-start',
        'preview-end',
        'preview-start',
        'preview-end',
      ]);
    });

    test('a second run request while confirming is ignored', () async {
      await start(production: true);
      final answer = Completer<bool>();
      var asked = 0;
      final first = controller.run(
        confirm: (_) {
          asked++;
          return answer.future;
        },
      );
      await pumpEventQueue();

      await controller.run(confirm: (_) async => true);
      expect(asked, 1);
      expect(repository.runs, isEmpty);

      answer.complete(false);
      await first;
      expect(repository.runs, isEmpty);
    });
  });

  group('cycles', () {
    late pb.MockCycleEdge optional;

    Future<void> startCyclic() async {
      optional = cycleEdge(
        'customers',
        'orders',
        'customers_preferred_fk',
        nullable: true,
      );
      await start(
        suggestion: MockSuggestion(
          spec: pb.MockSpec(
            seed: Int64(5),
            targets: [
              tableTarget_('orders', [
                sequenceRule('id'),
                foreignKeyRule('customer_id', 'customers'),
              ]),
              tableTarget_('customers', [
                sequenceRule('id'),
                foreignKeyRule('preferred_order_id', 'orders'),
              ]),
            ],
          ),
          cycles: [
            pb.MockCycle(
              edges: [
                cycleEdge('orders', 'customers', 'orders_customer_fk'),
                optional,
              ],
            ),
          ],
          fakerKinds: fakerKinds,
          warnings: const [],
        ),
      );
    }

    test('an open cycle blocks the run and names its edges', () async {
      await startCyclic();

      expect(state().openCycles, hasLength(1));
      expect(state().canRun, isFalse);
      expect(state().openCycles.single.edges.map((e) => e.constraintName), [
        'orders_customer_fk',
        'customers_preferred_fk',
      ]);
    });

    test('setting the nullable key to NULL unblocks and reorders', () async {
      await startCyclic();

      controller.setEdgeToNull(optional);

      expect(state().openCycles, isEmpty);
      expect(state().canRun, isTrue);
      final customers = state().spec.targets.firstWhere(
        (t) => targetName(t.target) == 'customers',
      );
      expect(customers.rules.last.nullRatio, 1);
      expect(state().spec.targets.map((t) => targetName(t.target)), [
        'customers',
        'orders',
      ]);
    });

    test('leaving a table out unblocks the run', () async {
      await startCyclic();

      controller.leaveOutOfCycle(tableRef('orders'));

      expect(state().openCycles, isEmpty);
      expect(state().spec.targets.map((t) => targetName(t.target)), [
        'customers',
      ]);
    });

    test('a key drawn from existing rows is no longer in the cycle', () async {
      await startCyclic();
      final customers = state().spec.targets.firstWhere(
        (t) => targetName(t.target) == 'customers',
      );

      controller
        ..selectTarget(targetKey(customers.target))
        ..updateRule(
          1,
          customers.rules[1].deepCopy()..foreignKey.fromExistingRows = true,
        );

      expect(state().openCycles, isEmpty);
    });
  });

  group('run', () {
    final customers = pb.MockTargetRef(table: tableRef('customers'));
    final orders = pb.MockTargetRef(table: tableRef('orders'));

    late Future<void> running;

    Future<void> startRun({
      bool production = false,
      MockRunConfirm? confirm,
    }) async {
      await start(production: production);
      running = controller.run(confirm: confirm ?? (_) async => true);
      await pumpEventQueue();
    }

    test('shows progress per target and the summary', () async {
      await startRun();
      expect(state().run!.running, isTrue);
      expect(state().run!.targets.map((t) => t.planned), [1000, 5000]);

      repository.lastRun.add(MockProgressEvent(customers, 400, 80000));
      await pumpEventQueue();
      expect(state().run!.targets.first.rows, 400);
      expect(state().run!.targets.first.rowsPerSecond, 80000);

      repository.lastRun
        ..add(MockTargetDoneEvent(customers, 1000, 12))
        ..add(MockProgressEvent(orders, 2500, 150000))
        ..add(MockTargetDoneEvent(orders, 5000, 40))
        ..add(
          MockSummaryEvent(6000, 52, [
            MockTargetDoneEvent(customers, 1000, 12),
            MockTargetDoneEvent(orders, 5000, 40),
          ]),
        );
      await repository.lastRun.close();
      await running;

      final run = state().run!;
      expect(run.running, isFalse);
      expect(run.succeeded, isTrue);
      expect(run.targets.every((t) => t.done), isTrue);
      expect(run.summary!.rows, 6000);
      expect(run.committedRows, 6000);
    });

    test('cancel is offered only after 300 ms', () async {
      await startRun();
      expect(state().run!.canCancel, isFalse);
      await controller.cancelRun();
      expect(state().run!.running, isTrue);

      await Future<void>.delayed(const Duration(milliseconds: 340));
      expect(state().run!.canCancel, isTrue);
    });

    test('cancel keeps the finished targets and reports them', () async {
      await startRun();
      await Future<void>.delayed(const Duration(milliseconds: 340));
      repository.lastRun
        ..add(MockTargetDoneEvent(customers, 1000, 12))
        ..add(MockProgressEvent(orders, 1500, 90000));
      await pumpEventQueue();

      await controller.cancelRun();
      await running;

      final run = state().run!;
      expect(repository.lastRun.hasListener, isFalse);
      expect(run.running, isFalse);
      expect(run.canceled, isTrue);
      expect(run.targets.first.done, isTrue);
      expect(run.targets.last.rows, 1500);
      expect(run.committedRows, 2500);
    });

    test('an error mid-run keeps what was committed', () async {
      await startRun();
      repository.lastRun
        ..add(MockTargetDoneEvent(customers, 1000, 12))
        ..add(
          const MockErrorEvent(
            MockFailure(
              MockErrorKind.MOCK_ERROR_KIND_CONSTRAINT,
              'duplicate key',
            ),
          ),
        )
        ..add(
          MockSummaryEvent(1000, 15, [
            MockTargetDoneEvent(customers, 1000, 12),
          ]),
        );
      await repository.lastRun.close();
      await running;

      final run = state().run!;
      expect(run.succeeded, isFalse);
      expect(run.failure!.kind, MockErrorKind.MOCK_ERROR_KIND_CONSTRAINT);
      expect(run.summary!.rows, 1000);
      expect(run.targets.first.done, isTrue);
    });

    test('a transport failure ends the run with its message', () async {
      await startRun();
      repository.lastRun.addError(
        const MockFailure(MockErrorKind.MOCK_ERROR_KIND_NETWORK, 'lost'),
      );
      await running;

      expect(state().run!.running, isFalse);
      expect(state().run!.failure!.message, 'lost');
    });

    test('a production connection asks first and sends confirmed', () async {
      final asked = <int>[];
      await startRun(
        production: true,
        confirm: (total) async {
          asked.add(total);
          return true;
        },
      );
      repository.lastRun.add(const MockSummaryEvent(0, 0, []));
      await repository.lastRun.close();
      await running;

      expect(asked, [6000]);
      expect(repository.runs.single.confirmed, isTrue);
    });

    test('declining the confirmation runs nothing', () async {
      await start(production: true);
      await controller.run(confirm: (_) async => false);

      expect(repository.runs, isEmpty);
      expect(state().run, isNull);
    });

    test('a confirmation the core asks for is asked and retried', () async {
      await start();
      repository.requireConfirmation = true;
      var asked = 0;

      final finished = controller.run(
        confirm: (_) async {
          asked++;
          return true;
        },
      );
      await pumpEventQueue();
      repository.lastRun.add(const MockSummaryEvent(0, 0, []));
      await repository.lastRun.close();
      await finished;

      expect(asked, 1);
      expect(repository.runs.map((r) => r.confirmed), [false, true]);
    });

    test('editing is ignored while a run is going', () async {
      await startRun();
      controller.setRows('t:.public.customers', 5);

      expect(state().spec.targets.first.rows, Int64(1000));
    });
  });
}
