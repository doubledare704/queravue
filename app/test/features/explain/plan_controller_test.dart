import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grpc/grpc.dart';
import 'package:queravue/core_client/gen/queravue/v1/explain.pb.dart';
import 'package:queravue/features/connections/domain/cancellation.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/explain/application/plan_controller.dart';
import 'package:queravue/features/explain/data/explain_repository.dart';

import '../../support/fake_query_repository.dart';
import 'plan_fixture.dart';

import 'fake_explain_repository.dart';

class _SlowCancelQueries extends FakeQueryRepository {
  Completer<void>? cancelCompleted;

  @override
  Future<void> cancel(String sessionId) async {
    await super.cancel(sessionId);
    await cancelCompleted?.future;
  }
}

void main() {
  const tab = 'tab-1';
  final provider = planControllerProvider(tab);
  final source = (
    connectionId: 'example',
    target: ExplainTarget(
      sql: SqlExplainTarget(text: 'UPDATE inventory SET count = 0'),
    ),
  );
  late FakeExplainRepository repository;
  late _SlowCancelQueries queries;
  late ProviderContainer container;
  late PlanController controller;

  setUp(() {
    repository = FakeExplainRepository();
    queries = _SlowCancelQueries();
    container = ProviderContainer(
      overrides: [
        explainRepositoryProvider.overrideWithValue(repository),
        queryRepositoryProvider.overrideWithValue(queries),
      ],
    );
    addTearDown(container.dispose);
    container.listen(provider, (_, _) {});
    controller = container.read(provider.notifier);
  });

  test('unsupported mode is shown without running a different mode', () async {
    repository.modes = [explainEstimate];
    await controller.load(source, explainAnalyze);
    expect(container.read(provider).modes, [explainEstimate]);
    expect(repository.requests, isEmpty);
    expect(container.read(provider).problem, contains('does not support'));

    await controller.run(explainEstimate);
    expect(repository.sessions, ['session-1']);
    expect(repository.requests.single.sessionId, 'session-1');
    expect(container.read(provider).plan!.plan.mode, explainEstimate);
  });

  for (final operation in [
    'run the UPDATE statement inside a transaction that is rolled back',
    'run the SELECT statement on a production connection',
  ]) {
    test('retries only after confirmation to $operation', () async {
      repository.respond = (request, _) => request.confirmed
          ? ExplainResponse(plan: fixturePlan())
          : ExplainResponse(
              error: ExplainError(
                kind: ExplainErrorKind.EXPLAIN_ERROR_KIND_CONFIRMATION_REQUIRED,
                operation: operation,
              ),
            );

      final target = operation.contains('SELECT')
          ? ExplainTarget(sql: SqlExplainTarget(text: 'SELECT 42'))
          : source.target;
      await controller.load((
        connectionId: source.connectionId,
        target: target,
      ), explainAnalyze);
      expect(repository.requests.single.confirmed, isFalse);
      expect(container.read(provider).confirmation, operation);
      expect(controller.statement, target.sql.text);
      await controller.resolveConfirmation(false);
      expect(repository.requests, hasLength(1));

      await controller.run(explainAnalyze);
      await controller.resolveConfirmation(true);
      expect(repository.requests.map((request) => request.confirmed), [
        false,
        false,
        true,
      ]);
      expect(repository.requests.last.target, target);
      expect(container.read(provider).plan, isNotNull);
    });
  }

  testWidgets('reveals Cancel after 300 ms and calls native cancel', (
    tester,
  ) async {
    repository.respond = (_, token) async {
      await token.whenCancelled;
      throw const OperationCancelled();
    };
    final run = controller.load(source, explainAnalyze);
    await tester.pump();
    expect(container.read(provider).busy, isTrue);
    await tester.pump(const Duration(milliseconds: 299));
    expect(container.read(provider).canCancel, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(container.read(provider).canCancel, isTrue);
    await controller.cancel();
    await run;

    expect(queries.cancelCalls, 1);
    expect(container.read(provider).busy, isFalse);
    expect(container.read(provider).canCancel, isFalse);
    expect(container.read(provider).problem, 'Explain cancelled.');
  });

  testWidgets(
    'early keyboard cancel holds the mode switch until native cancel finishes',
    (tester) async {
      repository.respond = (_, token) async {
        await token.whenCancelled;
        throw const OperationCancelled();
      };
      final run = controller.load(source, explainAnalyze);
      await tester.pump();
      expect(container.read(provider).canCancel, isFalse);

      final gate = queries.cancelCompleted = Completer<void>();
      final cancel = controller.cancel();
      await tester.pump();
      expect(queries.cancelCalls, 1);
      expect(container.read(provider).busy, isTrue);
      await controller.run(explainEstimate);
      expect(repository.requests, hasLength(1));

      gate.complete();
      await tester.pump();
      await cancel;
      await run;
      expect(container.read(provider).busy, isFalse);

      repository.respond = null;
      await controller.run(explainEstimate);
      expect(repository.requests.last.mode, explainEstimate);
    },
  );

  test(
    'declining Analyze keeps the preceding estimated plan selected',
    () async {
      await controller.load(source, explainEstimate);
      final estimate = container.read(provider).plan;
      repository.respond = (_, _) => ExplainResponse(
        error: ExplainError(
          kind: ExplainErrorKind.EXPLAIN_ERROR_KIND_CONFIRMATION_REQUIRED,
        ),
      );
      await controller.run(explainAnalyze);
      await controller.resolveConfirmation(false);
      expect(container.read(provider).mode, explainEstimate);
      expect(container.read(provider).plan, same(estimate));
      expect(container.read(provider).confirmation, isNull);
      expect(repository.requests, hasLength(2));
    },
  );

  test('shows in-band and transport failures without a confirmation', () async {
    repository.respond = (_, _) => ExplainResponse(
      error: ExplainError(
        kind: ExplainErrorKind.EXPLAIN_ERROR_KIND_INVALID,
        message: 'Expected a single statement',
      ),
    );
    await controller.load(source, explainEstimate);
    expect(container.read(provider).problem, 'Expected a single statement');

    repository.respond = (_, _) =>
        throw GrpcError.unavailable('Core disconnected');
    await controller.run(explainEstimate);
    expect(container.read(provider).problem, 'Core disconnected');
    expect(container.read(provider).confirmation, isNull);
  });

  test('shows an options error before sending an explain', () async {
    repository.optionsError = GrpcError.failedPrecondition(
      'Explain is unavailable',
    );
    await controller.load(source, explainEstimate);
    expect(container.read(provider).problem, 'Explain is unavailable');
    expect(repository.requests, isEmpty);
  });
}
