import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/tasks/application/job_editor_controller.dart';
import 'package:queravue/features/compare/data/compare_repository.dart';
import 'package:queravue/features/tasks/data/job_editor_repository.dart';
import 'package:queravue/features/tasks/data/sync_repository.dart';
import 'package:queravue/features/tasks/domain/job_draft.dart';
import 'package:queravue/features/tasks/domain/task_models.dart';
import 'package:queravue/features/tasks/presentation/job_editor_dialog.dart';
import 'package:queravue/features/workspace/data/workspace_repository.dart';

import 'fake_compare.dart' show FakeCompareRepository;
import 'fake_sync.dart';
import 'fake_task_manager.dart';
import 'shell_workspace_fakes.dart';

class FakeJobEditorRepository implements JobEditorRepository {
  TaskCapabilitiesModel capabilitiesValue = const TaskCapabilitiesModel(
    jobKinds: [JobKind.script, JobKind.export, JobKind.import],
    channelTypes: [ChannelType.desktop, ChannelType.webhook, ChannelType.slack],
    suggestedTimeZone: 'Europe/Kyiv',
  );
  List<ChannelModel> channels = const [
    ChannelModel(id: 'desk', name: 'Desktop', type: ChannelType.desktop),
    ChannelModel(id: 'slack', name: 'ops-slack', type: ChannelType.slack),
  ];
  List<OutputRootModel> roots = const [
    OutputRootModel(id: 'out', name: 'Exports', path: '/data/exports'),
  ];
  JobDraft? stored;
  JobValidationModel validation = const JobValidationModel();
  SchedulePreviewModel preview = SchedulePreviewModel(
    fires: [
      ScheduleFireModel(
        triggerId: 't1',
        at: DateTime.utc(2027, 3, 27, 23),
        utcOffsetSeconds: 7200,
        localText: '2027-03-28 01:00 EET',
      ),
      ScheduleFireModel(
        triggerId: 't1',
        at: DateTime.utc(2027, 3, 28, 23),
        utcOffsetSeconds: 10800,
        localText: '2027-03-29 02:00 EEST',
      ),
    ],
  );
  TaskFailure? saveFailureUnlessConfirmed;
  TaskFailure? saveFailure;

  final saves = <({JobDraft draft, bool confirmed})>[];
  final validated = <JobDraft>[];
  final previewed = <List<TriggerModel>>[];

  @override
  Future<TaskResult<TaskCapabilitiesModel>> capabilities() async =>
      TaskResult.ok(capabilitiesValue);

  @override
  Future<TaskResult<JobDraft>> getJob(String jobId) async => stored == null
      ? const TaskResult.failed(
          TaskFailure(
            kind: TaskFailureKind.other,
            code: 'NOT_FOUND',
            message: 'no job',
          ),
        )
      : TaskResult.ok(stored!);

  @override
  Future<TaskResult<JobDraft>> saveJob(
    JobDraft draft, {
    bool confirmed = false,
  }) async {
    saves.add((draft: draft, confirmed: confirmed));
    if (saveFailure != null) return TaskResult.failed(saveFailure!);
    if (!confirmed && saveFailureUnlessConfirmed != null) {
      return TaskResult.failed(saveFailureUnlessConfirmed!);
    }
    return TaskResult.ok(
      draft.copyWith(
        id: draft.id.isEmpty ? 'job-1' : draft.id,
        version: draft.version + 1,
      ),
    );
  }

  @override
  Future<TaskResult<JobValidationModel>> validate(JobDraft draft) async {
    validated.add(draft);
    return TaskResult.ok(validation);
  }

  @override
  Future<TaskResult<SchedulePreviewModel>> previewSchedule(
    List<TriggerModel> triggers, {
    int count = 5,
    DateTime? from,
  }) async {
    previewed.add(triggers);
    return TaskResult.ok(preview);
  }

  @override
  Future<TaskResult<List<ChannelModel>>> listChannels() async =>
      TaskResult.ok(channels);

  @override
  Future<TaskResult<ChannelModel>> saveChannel(
    ChannelModel channel,
    ChannelSecretsInput secrets,
  ) async {
    savedChannels.add((channel: channel, secrets: secrets));
    channels = [
      ...channels,
      ChannelModel(id: 'new', name: channel.name, type: channel.type),
    ];
    return TaskResult.ok(channels.last);
  }

  final savedChannels =
      <({ChannelModel channel, ChannelSecretsInput secrets})>[];
  final tested = <String>[];
  final deletedChannels = <String>[];

  @override
  Future<TaskFailure?> deleteChannel(String channelId) async {
    deletedChannels.add(channelId);
    channels = [
      for (final c in channels)
        if (c.id != channelId) c,
    ];
    return null;
  }

  @override
  Future<TaskResult<bool>> testChannel(String channelId) async {
    tested.add(channelId);
    return const TaskResult.ok(true);
  }

  @override
  Future<TaskResult<List<OutputRootModel>>> outputRoots() async =>
      TaskResult.ok(roots);
}

class JobEditorHarness {
  JobEditorHarness({
    FakeJobEditorRepository? editor,
    TaskHarness? tasks,
    FakeSyncRepository? sync,
    FakeCompareRepository? compare,
    this.capabilities = const {'tasks', 'agent'},
  }) : editor = editor ?? FakeJobEditorRepository(),
       tasks = tasks ?? TaskHarness(),
       sync = sync ?? FakeSyncRepository(),
       compare = compare ?? FakeCompareRepository();

  final FakeJobEditorRepository editor;
  final TaskHarness tasks;
  final FakeSyncRepository sync;
  final FakeCompareRepository compare;
  final Set<String> capabilities;

  List<Override> overrides() => [
    ...taskOverrides(
      tasks: tasks.tasks,
      agent: tasks.agent,
      control: tasks.control,
      connections: fakeConnections(production: true),
      capabilities: capabilities,
    ),
    syncRepositoryProvider.overrideWithValue(sync),
    compareRepositoryProvider.overrideWithValue(compare),
    jobEditorRepositoryProvider.overrideWithValue(editor),
    workspaceRepositoryProvider.overrideWithValue(FakeWorkspaceRepository()),
    jobEditorDebounceProvider.overrideWithValue(Duration.zero),
  ];

  Future<void> pumpEditor(
    WidgetTester tester, {
    JobEditorRequest request = const JobEditorRequest(),
    Size size = const Size(1000, 900),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
          home: Scaffold(
            body: RepaintBoundary(
              key: const Key('task-golden'),
              child: JobEditorDialog(request: request),
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> pumpLauncher(
    WidgetTester tester,
    JobEditorRequest request, {
    void Function(JobSaved?)? onResult,
  }) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides(),
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                key: const Key('open-editor'),
                onPressed: () async {
                  final saved = await showJobEditor(context, request);
                  onResult?.call(saved);
                },
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('open-editor')));
    await settle(tester);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }
}
