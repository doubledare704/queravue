import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/tasks/application/run_log_controller.dart';
import 'package:queravue/features/tasks/application/tasks_controller.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

import '../../support/fake_task_manager.dart';
import '../../support/fakes.dart';

LogLineEvent _line(int seq, [LogLevel level = LogLevel.info]) =>
    LogLineEvent(seq: seq, level: level, message: 'line $seq');

void main() {
  late ScriptedTaskRepository repository;
  late ProviderContainer container;

  Future<void> pump() => Future<void>.delayed(const Duration(milliseconds: 20));

  RunLogState log() => container.read(runLogProvider('r1'));
  RunLogController controller() =>
      container.read(runLogProvider('r1').notifier);

  setUp(() async {
    repository = ScriptedTaskRepository();
    container = ProviderContainer(
      overrides: taskOverrides(
        tasks: repository,
        agent: FakeAgentRepository(),
        control: FakeAgentAttachControl(),
      ),
    );
    addTearDown(container.dispose);
    container.listen(tasksControllerProvider, (_, _) {});
    container.listen(runLogProvider('r1'), (_, _) {});
    await pump();
    repository.latest.add(
      TaskSnapshotEvent(
        jobs: [fakeJob('a')],
        activeRuns: [fakeRun('r1', status: RunStatus.running)],
      ),
    );
    await pump();
  });

  test('lines and gaps are appended in order', () async {
    repository.logOf('r1')
      ..add(_line(1))
      ..add(const LogGapEvent(40))
      ..add(_line(42, LogLevel.error));
    await pump();

    expect(log().rows.map((r) => r.text), [
      'line 1',
      '… 40 lines omitted …',
      'line 42',
    ]);
  });

  test('at most 5,000 lines are held', () async {
    final stream = repository.logOf('r1');
    addTearDown(stream.close);
    for (var i = 1; i <= maxLogLinesInMemory + 250; i++) {
      stream.add(_line(i));
    }
    await pump();

    expect(log().rows, hasLength(maxLogLinesInMemory));
    expect(log().rows.first.text, 'line 251');
    expect(log().rows.last.text, 'line ${maxLogLinesInMemory + 250}');
    expect(log().trimmed, 250);
  });

  test('pause holds new lines until resume', () async {
    final stream = repository.logOf('r1');
    addTearDown(stream.close);
    stream.add(_line(1));
    await pump();

    controller().pause();
    stream
      ..add(_line(2))
      ..add(_line(3));
    await pump();
    expect(log().rows, hasLength(1));
    expect(log().held, 2);

    controller().resume();
    expect(log().rows.map((r) => r.text), ['line 1', 'line 2', 'line 3']);
    expect(log().held, 0);
  });

  test('copy text joins the held lines', () async {
    repository.logOf('r1')
      ..add(_line(1))
      ..add(_line(2));
    await pump();
    expect(controller().copyText(), 'line 1\nline 2');
  });

  test('a dropped stream resumes after the last line seen', () async {
    repository.logOf('r1')
      ..add(_line(1))
      ..add(_line(2));
    await pump();

    repository.logOf('r1').addError(StateError('lost'));
    await pump();
    expect(repository.logFromSeq, [0, 3]);

    repository.logOf('r1')
      ..add(_line(2))
      ..add(_line(3));
    await pump();
    expect(log().rows.map((r) => r.text), ['line 1', 'line 2', 'line 3']);
    expect(log().reconnecting, isFalse);
  });

  test('a stream that ends while the run is active is resumed', () async {
    repository.logOf('r1').add(_line(1));
    await pump();

    await repository.logOf('r1').close();
    await pump();

    expect(repository.logFromSeq, [0, 2]);
  });

  test('a stream that ends after the run finished stays closed', () async {
    repository.logOf('r1').add(_line(1));
    await pump();
    repository.latest.add(
      RunChangedEvent(fakeRun('r1', status: RunStatus.succeeded)),
    );
    await pump();

    await repository.logOf('r1').close();
    await pump();

    expect(repository.logFromSeq, [0]);
    expect(log().reconnecting, isFalse);
  });
}
