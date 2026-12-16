import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/editor/application/query_run.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/domain/query_models.dart';

import '../../support/fake_query_repository.dart';

class _SlowOpen extends FakeQueryRepository {
  final gate = Completer<void>();

  @override
  Future<SessionInfo> openSession(String connectionId) async {
    await gate.future;
    return super.openSession(connectionId);
  }
}

void main() {
  late _SlowOpen repo;
  late ProviderContainer container;

  setUp(() {
    repo = _SlowOpen();
    container = ProviderContainer(
      overrides: [queryRepositoryProvider.overrideWithValue(repo)],
    );
    addTearDown(container.dispose);
    container.listen(queryRunProvider('t'), (_, _) {});
    container.read(queryRunProvider('t').notifier).bind('c');
  });

  test('concurrent callers share one session open', () async {
    final run = container.read(queryRunProvider('t').notifier);
    final a = run.ensureSessionId();
    final b = run.ensureSessionId();
    repo.gate.complete();
    expect(await a, await b);
    expect(repo.openSessions, 1);
  });

  test('a session that opens after the tab closed is released', () async {
    final run = container.read(queryRunProvider('t').notifier);
    final id = run.ensureSessionId();
    container.invalidate(queryRunProvider('t'));
    repo.gate.complete();
    expect(await id, isNull);
    await Future<void>.delayed(Duration.zero);
    expect(repo.closedSessions, ['session-1']);
  });
}
