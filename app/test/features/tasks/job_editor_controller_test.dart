import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/tasks/application/job_editor_controller.dart';
import 'package:queravue/features/tasks/domain/job_draft.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';

import '../../support/fake_job_editor.dart';
import '../../support/fake_task_manager.dart';

void main() {
  late JobEditorHarness h;
  late ProviderContainer container;

  setUp(() => h = JobEditorHarness());
  tearDown(() => container.dispose());

  Future<JobEditorController> open([
    JobEditorRequest request = const JobEditorRequest(),
  ]) async {
    container = ProviderContainer(overrides: h.overrides());
    await container.read(connectionsControllerProvider.future);
    final provider = jobEditorControllerProvider(request);
    container.listen(provider, (_, _) {});
    for (var i = 0; i < 10; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    return container.read(provider.notifier);
  }

  JobEditorState stateOf([
    JobEditorRequest request = const JobEditorRequest(),
  ]) => container.read(jobEditorControllerProvider(request));

  JobDraft validScript() => const JobDraft(
    name: 'Nightly',
    connectionId: 'c2',
    script: ScriptDraft(inlineText: 'SELECT 1'),
  );

  test('a new job gets a nightly trigger in the suggested zone and desktop on failure', () async {
    await open();
    final s = stateOf();
    expect(s.phase, EditorPhase.ready);
    expect(s.draft.triggers.single.expression, '0 2 * * *');
    expect(s.draft.triggers.single.timeZone, 'Europe/Kyiv');
    expect(s.draft.notify.single.channelId, 'desk');
    expect(s.draft.notify.single.events, {NotifyEvent.failure});
  });

  test('only the kinds core returns are offered', () async {
    h.editor.capabilitiesValue = const TaskCapabilitiesModel(
      jobKinds: [JobKind.script, JobKind.export],
      suggestedTimeZone: 'UTC',
    );
    final c = await open();
    expect(stateOf().offeredKinds, [JobKind.script, JobKind.export]);
    c.setKind(JobKind.import);
    expect(stateOf().draft.kind, JobKind.script);
  });

  test('a prefilled kind core does not offer blocks saving', () async {
    h.editor.capabilitiesValue = const TaskCapabilitiesModel(
      jobKinds: [JobKind.script, JobKind.export],
    );
    final request = JobEditorRequest(
      prefill: const JobDraft(
        name: 'Import orders',
        connectionId: 'c2',
        kind: JobKind.import,
      ),
    );
    await open(request);
    final s = stateOf(request);
    expect(s.kindOffered, isFalse);
    expect(s.canSave, isFalse);
    expect(s.problems.first, contains('cannot schedule'));
  });

  test('problems name what is missing', () async {
    await open();
    expect(
      stateOf().problems,
      containsAll(['Give the job a name.', 'Choose a connection.']),
    );
    expect(stateOf().canSave, isFalse);
  });

  test(
    'a single approved folder is preselected for export and import',
    () async {
      final request = JobEditorRequest(
        prefill: validScript().copyWith(kind: JobKind.export),
      );
      await open(request);
      expect(stateOf(request).draft.export.outputRootId, 'out');
      expect(stateOf(request).draft.import.inputRootId, 'out');
    },
  );

  test('changing a trigger validates and previews the schedule', () async {
    final c = await open();
    h.editor.previewed.clear();
    c.addTrigger(TriggerKind.interval);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(h.editor.previewed, isNotEmpty);
    expect(h.editor.previewed.last, hasLength(2));
    expect(stateOf().preview!.fires, hasLength(2));
  });

  test('a core validation error blocks saving', () async {
    final request = JobEditorRequest(prefill: validScript());
    h.editor.validation = const JobValidationModel(
      errors: [
        TaskFailure(
          kind: TaskFailureKind.invalid,
          code: 'INVALID',
          message: 'statement 2 does not parse',
        ),
      ],
    );
    await open(request);
    final s = stateOf(request);
    expect(s.validation!.errors.single.message, contains('statement 2'));
    expect(s.canSave, isFalse);
  });

  test('a production connection defaults new scripts to read-only', () async {
    final request = JobEditorRequest(
      prefill: validScript().copyWith(
        connectionId: 'c1',
        script: const ScriptDraft(inlineText: 'SELECT 1', allowWrites: true),
      ),
    );
    await open(request);
    expect(stateOf(request).production, isTrue);
    expect(stateOf(request).draft.script.allowWrites, isFalse);
  });

  test(
    'save asks for confirmation, then retries confirmed with the effects',
    () async {
      final request = JobEditorRequest(prefill: validScript());
      h.editor.validation = const JobValidationModel(
        effects: ['2 write statements', '1 DDL statement'],
        needsConfirmation: true,
      );
      h.editor.saveFailureUnlessConfirmed = productionConfirmation;
      final c = await open(request);

      final first = await c.save();
      expect(first, isA<JobNeedsConfirmation>());
      expect((first as JobNeedsConfirmation).effects, [
        '2 write statements',
        '1 DDL statement',
      ]);

      final second = await c.save(confirmed: true);
      expect(second, isA<JobSaved>());
      expect(h.editor.saves.map((s) => s.confirmed), [false, true]);
      expect(stateOf(request).draft.id, 'job-1');
    },
  );

  test('a version conflict is reported and kept', () async {
    final request = JobEditorRequest(prefill: validScript());
    h.editor.saveFailure = const TaskFailure(
      kind: TaskFailureKind.conflict,
      code: 'CONFLICT',
      message: 'version changed',
    );
    final c = await open(request);
    final outcome = await c.save();
    expect(outcome, isA<JobSaveFailed>());
    expect(stateOf(request).failure!.isConflict, isTrue);
    expect(stateOf(request).phase, EditorPhase.ready);
  });

  test('duplicating copies the job as a disabled new one', () async {
    h.editor.stored = validScript().copyWith(id: 'j9', version: 4);
    final request = const JobEditorRequest(jobId: 'j9', duplicate: true);
    await open(request);
    final d = stateOf(request).draft;
    expect(d.isNew, isTrue);
    expect(d.enabled, isFalse);
    expect(d.name, 'Nightly copy');
  });

  test('editing keeps the id and sends the version it read', () async {
    h.editor.stored = validScript().copyWith(id: 'j9', version: 4);
    const request = JobEditorRequest(jobId: 'j9');
    final c = await open(request);
    await c.save();
    final sent = h.editor.saves.single.draft;
    expect((sent.id, sent.version), ('j9', 4));
  });

  test('a job that cannot load shows the failure', () async {
    const request = JobEditorRequest(jobId: 'missing');
    await open(request);
    expect(stateOf(request).phase, EditorPhase.loadFailed);
  });
}
