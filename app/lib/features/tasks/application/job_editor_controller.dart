import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connections_controller.dart';
import '../data/job_editor_repository.dart';
import '../domain/job_draft.dart';
import '../domain/sync_models.dart';
import '../domain/task_models.dart';
import 'sync_capability.dart';

const supportedEditorKinds = [
  JobKind.script,
  JobKind.export,
  JobKind.import,
  JobKind.compare,
];

@immutable
class JobEditorRequest {
  const JobEditorRequest({this.jobId, this.duplicate = false, this.prefill});

  final String? jobId;
  final bool duplicate;
  final JobDraft? prefill;
}

enum EditorPhase { loading, ready, saving, loadFailed }

sealed class JobSaveOutcome {
  const JobSaveOutcome();
}

final class JobSaved extends JobSaveOutcome {
  const JobSaved(this.job);

  final JobDraft job;
}

final class JobNeedsConfirmation extends JobSaveOutcome {
  const JobNeedsConfirmation(this.failure, this.effects);

  final TaskFailure failure;
  final List<String> effects;
}

final class JobSaveFailed extends JobSaveOutcome {
  const JobSaveFailed(this.failure);

  final TaskFailure failure;
}

@immutable
class JobEditorState {
  const JobEditorState({
    this.phase = EditorPhase.loading,
    this.draft = const JobDraft(),
    this.capabilities = const TaskCapabilitiesModel(),
    this.channels = const [],
    this.roots = const [],
    this.production = false,
    this.syncAvailable = false,
    this.validation,
    this.validating = false,
    this.preview,
    this.failure,
  });

  final EditorPhase phase;
  final JobDraft draft;
  final TaskCapabilitiesModel capabilities;
  final List<ChannelModel> channels;
  final List<OutputRootModel> roots;
  final bool production;
  final bool syncAvailable;
  final JobValidationModel? validation;
  final bool validating;
  final SchedulePreviewModel? preview;
  final TaskFailure? failure;

  bool get busy => phase == EditorPhase.saving;

  List<JobKind> get offeredKinds => [
    for (final k in supportedEditorKinds)
      if (capabilities.offers(k)) k,
    if (syncAvailable) JobKind.sync,
  ];

  bool get kindOffered => offeredKinds.contains(draft.kind);

  List<String> get problems => [
    if (phase != EditorPhase.loading && !kindOffered)
      'This Queravue core cannot schedule ${draft.kind.name} jobs.',
    ...jobProblems(
      draft,
      minInterval: capabilities.minIntervalSeconds,
      maxTriggerCount: capabilities.maxTriggers,
    ),
  ];

  bool get canSave =>
      phase == EditorPhase.ready &&
      problems.isEmpty &&
      (validation?.isValid ?? true);

  JobEditorState copyWith({
    EditorPhase? phase,
    JobDraft? draft,
    TaskCapabilitiesModel? capabilities,
    List<ChannelModel>? channels,
    List<OutputRootModel>? roots,
    bool? production,
    bool? syncAvailable,
    JobValidationModel? validation,
    bool clearValidation = false,
    bool? validating,
    SchedulePreviewModel? preview,
    bool clearPreview = false,
    TaskFailure? failure,
    bool clearFailure = false,
  }) => JobEditorState(
    phase: phase ?? this.phase,
    draft: draft ?? this.draft,
    capabilities: capabilities ?? this.capabilities,
    channels: channels ?? this.channels,
    roots: roots ?? this.roots,
    production: production ?? this.production,
    syncAvailable: syncAvailable ?? this.syncAvailable,
    validation: clearValidation ? null : (validation ?? this.validation),
    validating: validating ?? this.validating,
    preview: clearPreview ? null : (preview ?? this.preview),
    failure: clearFailure ? null : (failure ?? this.failure),
  );
}

List<String> syncProblems(SyncDraft s) => [
  if (s.sourceConnectionId.isEmpty) 'Choose the sync source.',
  if (s.targetConnectionId.isEmpty) 'Choose the sync target.',
  if (s.sourceConnectionId.isNotEmpty &&
      s.sourceConnectionId == s.targetConnectionId)
    'Source and target must be different connections.',
  if (s.tables.isEmpty) 'Choose the tables to sync.',
  if (s.lagLimitInvalid) lagLimitProblem,
];

bool _notifiesOnSuccess(JobDraft d) => d.notify.any(
  (r) => r.channelId.isNotEmpty && r.events.contains(NotifyEvent.success),
);

List<String> jobProblems(
  JobDraft d, {
  int minInterval = minIntervalSeconds,
  int maxTriggerCount = maxTriggers,
}) {
  final problems = <String>[];
  if (d.name.trim().isEmpty) problems.add('Give the job a name.');
  if (d.connectionId.isEmpty && d.kind != JobKind.sync) {
    problems.add('Choose a connection.');
  }
  switch (d.kind) {
    case JobKind.script:
      if (!d.script.hasSource) {
        problems.add('Choose a script file or enter script text.');
      }
    case JobKind.export:
      if (d.export.source == null) problems.add('Choose what to export.');
      if (d.export.outputRootId.isEmpty) {
        problems.add('Choose an output folder.');
      }
      if (d.export.nameTemplate.trim().isEmpty) {
        problems.add('Enter a file name template.');
      }
    case JobKind.import:
      if (d.import.inputRootId.isEmpty || d.import.path.trim().isEmpty) {
        problems.add('Choose the input file.');
      }
      if (d.import.target == null) problems.add('Choose the import target.');
    case JobKind.compare:
      if (d.compare.targetConnectionId.isEmpty) {
        problems.add('Choose the connection to compare against.');
      }
      if (!d.compare.schema && !d.compare.data) {
        problems.add('Compare schema, data or both.');
      }
      if (d.compare.data && d.compare.pairs.isEmpty) {
        problems.add('Set the table pairs in the Compare tab first.');
      }
      if (d.compare.notifyOnDrift && !_notifiesOnSuccess(d)) {
        problems.add(
          'Notify on drift needs a notification rule with the Success event.',
        );
      }
    case JobKind.sync:
      problems.addAll(syncProblems(d.sync));
    case JobKind.unspecified:
      problems.add('This job kind cannot be edited here.');
  }
  if (d.triggers.length > maxTriggerCount) {
    problems.add('At most $maxTriggerCount triggers.');
  }
  for (final t in d.triggers) {
    switch (t.kind) {
      case TriggerKind.cron:
        if (t.expression.trim().isEmpty) {
          problems.add('A cron trigger is empty.');
        }
        if (t.timeZone.trim().isEmpty) {
          problems.add('Choose a time zone for the cron trigger.');
        }
      case TriggerKind.interval:
        if (t.everySeconds < minInterval) {
          problems.add('An interval must be at least $minInterval seconds.');
        }
      case TriggerKind.once:
        if (t.at == null) {
          problems.add('Pick the time for the one-off trigger.');
        }
    }
  }
  final p = d.policy;
  if (p.timeoutSeconds < minTimeoutSeconds ||
      p.timeoutSeconds > maxTimeoutSeconds) {
    problems.add('Timeout must be between 10 s and 24 h.');
  }
  return problems;
}

final jobEditorDebounceProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 400),
);

final jobEditorControllerProvider = NotifierProvider.autoDispose
    .family<JobEditorController, JobEditorState, JobEditorRequest>(
      JobEditorController.new,
    );

class JobEditorController extends Notifier<JobEditorState> {
  JobEditorController(this.request);

  final JobEditorRequest request;
  Timer? _debounce;
  int _revalidation = 0;

  JobEditorRepository get _repo => ref.read(jobEditorRepositoryProvider);

  @override
  JobEditorState build() {
    ref.onDispose(() => _debounce?.cancel());
    scheduleMicrotask(() {
      if (ref.mounted) unawaited(_load());
    });
    return const JobEditorState();
  }

  Future<void> _load() async {
    final caps = await _repo.capabilities();
    if (!ref.mounted) return;
    if (!caps.isOk) {
      state = state.copyWith(
        phase: EditorPhase.loadFailed,
        failure: caps.error,
      );
      return;
    }
    final channels = await _repo.listChannels();
    final roots = await _repo.outputRoots();
    if (!ref.mounted) return;

    var draft = request.prefill ?? const JobDraft();
    final jobId = request.jobId;
    if (jobId != null) {
      final loaded = await _repo.getJob(jobId);
      if (!ref.mounted) return;
      if (!loaded.isOk) {
        state = state.copyWith(
          phase: EditorPhase.loadFailed,
          failure: loaded.error,
        );
        return;
      }
      draft = loaded.value!;
      if (request.duplicate) {
        draft = draft.copyWith(
          id: '',
          version: 0,
          enabled: false,
          name: '${draft.name} copy',
          sync: draft.sync.copyWith(sourceHandle: ''),
        );
      }
    }

    final capabilities = caps.value!;
    final channelList = channels.value ?? const <ChannelModel>[];
    draft = _withDefaults(
      draft,
      capabilities,
      channelList,
      roots.value ?? const [],
    );
    state = state.copyWith(
      phase: EditorPhase.ready,
      draft: draft,
      capabilities: capabilities,
      channels: channelList,
      roots: roots.value ?? const [],
      production: _isProduction(draft.connectionId),
      syncAvailable: ref.read(syncAvailableProvider),
    );
    _scheduleRevalidate();
  }

  JobDraft _withDefaults(
    JobDraft draft,
    TaskCapabilitiesModel caps,
    List<ChannelModel> channels,
    List<OutputRootModel> roots,
  ) {
    var next = draft;
    final offered = [
      for (final k in supportedEditorKinds)
        if (caps.offers(k)) k,
      if (ref.read(syncAvailableProvider)) JobKind.sync,
    ];
    if (request.prefill == null &&
        offered.isNotEmpty &&
        !offered.contains(next.kind)) {
      next = next.copyWith(kind: offered.first);
    }
    if (next.isNew && next.triggers.isEmpty) {
      next = next.copyWith(triggers: [_newCron(caps.suggestedTimeZone)]);
    }
    if (next.isNew && next.notify.isEmpty) {
      final desktop = channels
          .where((c) => c.type == ChannelType.desktop)
          .firstOrNull;
      if (desktop != null) {
        next = next.copyWith(
          notify: [
            NotifyRuleDraft(
              channelId: desktop.id,
              events: {
                NotifyEvent.failure,
                if (next.kind == JobKind.compare && next.compare.notifyOnDrift)
                  NotifyEvent.success,
              },
            ),
          ],
        );
      }
    }
    if (roots.length == 1) {
      final only = roots.single.id;
      if (next.export.outputRootId.isEmpty) {
        next = next.copyWith(export: next.export.copyWith(outputRootId: only));
      }
      if (next.import.inputRootId.isEmpty) {
        next = next.copyWith(import: next.import.copyWith(inputRootId: only));
      }
    }
    if (next.isNew && next.kind == JobKind.script) {
      final production = _isProduction(next.connectionId);
      next = next.copyWith(
        script: next.script.copyWith(
          allowWrites: production ? false : next.script.allowWrites,
        ),
      );
    }
    return next;
  }

  bool _isProduction(String connectionId) =>
      ref
          .read(connectionsControllerProvider)
          .value
          ?.where((c) => c.id == connectionId)
          .firstOrNull
          ?.production ??
      false;

  int _triggerSeq = 0;

  TriggerModel _newCron(String zone, {String expression = '0 2 * * *'}) =>
      TriggerModel(
        id: 'trigger-${++_triggerSeq}',
        enabled: true,
        kind: TriggerKind.cron,
        expression: expression,
        timeZone: zone,
      );

  void _update(JobDraft draft, {bool schedule = false}) {
    state = state.copyWith(
      draft: draft,
      clearFailure: true,
      production: _isProduction(draft.connectionId),
    );
    _scheduleRevalidate(preview: schedule);
  }

  Future<void> reloadChannels() async {
    final result = await _repo.listChannels();
    if (!ref.mounted || !result.isOk) return;
    state = state.copyWith(channels: result.value);
  }

  void setName(String value) => _update(state.draft.copyWith(name: value));

  void setEnabled(bool value) => _update(state.draft.copyWith(enabled: value));

  void setConnection(String id) {
    var draft = state.draft.copyWith(connectionId: id);
    if (draft.kind == JobKind.compare && id != state.draft.connectionId) {
      draft = draft.copyWith(
        compare: draft.compare.copyWith(sourceDatabase: '', pairs: const []),
      );
    }
    if (draft.isNew && _isProduction(id)) {
      draft = draft.copyWith(script: draft.script.copyWith(allowWrites: false));
    }
    _update(draft);
  }

  void setKind(JobKind kind) {
    if (!state.offeredKinds.contains(kind)) return;
    var draft = state.draft.copyWith(kind: kind);
    if (kind == JobKind.sync && draft.sync.sourceConnectionId.isEmpty) {
      draft = draft.copyWith(
        sync: draft.sync.copyWith(sourceConnectionId: draft.connectionId),
      );
    }
    _update(draft);
  }

  void updateSync(SyncDraft sync) => _update(
    state.draft.copyWith(sync: sync, connectionId: sync.sourceConnectionId),
  );

  void updateScript(ScriptDraft script) =>
      _update(state.draft.copyWith(script: script));

  void updateExport(ExportDraft export) =>
      _update(state.draft.copyWith(export: export));

  void updateImport(ImportDraft import) =>
      _update(state.draft.copyWith(import: import));

  void updateCompare(CompareDraft compare) =>
      _update(state.draft.copyWith(compare: compare));

  void updatePolicy(PolicyDraft policy) =>
      _update(state.draft.copyWith(policy: policy));

  void setNotify(List<NotifyRuleDraft> rules) =>
      _update(state.draft.copyWith(notify: rules));

  void addTrigger(TriggerKind kind, {String expression = '0 2 * * *'}) {
    if (state.draft.triggers.length >= state.capabilities.maxTriggers) return;
    final zone = state.capabilities.suggestedTimeZone;
    final id = 'trigger-${++_triggerSeq}-${state.draft.triggers.length}';
    final trigger = switch (kind) {
      TriggerKind.cron => TriggerModel(
        id: id,
        enabled: true,
        kind: kind,
        expression: expression,
        timeZone: zone,
      ),
      TriggerKind.interval => TriggerModel(
        id: id,
        enabled: true,
        kind: kind,
        everySeconds: 3600,
        at: DateTime.now(),
      ),
      TriggerKind.once => TriggerModel(
        id: id,
        enabled: true,
        kind: kind,
        at: DateTime.now().add(const Duration(hours: 1)),
      ),
    };
    _update(
      state.draft.copyWith(triggers: [...state.draft.triggers, trigger]),
      schedule: true,
    );
  }

  void updateTrigger(TriggerModel trigger) => _update(
    state.draft.copyWith(
      triggers: [
        for (final t in state.draft.triggers) t.id == trigger.id ? trigger : t,
      ],
    ),
    schedule: true,
  );

  void removeTrigger(String id) => _update(
    state.draft.copyWith(
      triggers: [
        for (final t in state.draft.triggers)
          if (t.id != id) t,
      ],
    ),
    schedule: true,
  );

  void _scheduleRevalidate({bool preview = true}) {
    _debounce?.cancel();
    final delay = ref.read(jobEditorDebounceProvider);
    _debounce = Timer(delay, () => unawaited(revalidate(preview: preview)));
  }

  Future<void> revalidate({bool preview = true}) async {
    if (state.phase != EditorPhase.ready) return;
    final token = ++_revalidation;
    final draft = state.draft;
    state = state.copyWith(validating: true);
    final validation = draft.connectionId.isEmpty
        ? null
        : await _repo.validate(draft);
    final schedule = preview && draft.triggers.isNotEmpty
        ? await _repo.previewSchedule(draft.triggers)
        : null;
    if (!ref.mounted || token != _revalidation) return;
    state = state.copyWith(
      validating: false,
      validation: validation == null
          ? null
          : (validation.isOk
                ? validation.value
                : JobValidationModel(errors: [validation.error!])),
      clearValidation: validation == null,
      preview: schedule?.value ?? state.preview,
      clearPreview: draft.triggers.isEmpty,
    );
  }

  Future<JobSaveOutcome> save({bool confirmed = false}) async {
    if (!state.canSave) {
      return JobSaveFailed(
        TaskFailure(
          kind: TaskFailureKind.invalid,
          code: 'INVALID',
          message: state.problems.firstOrNull ?? 'The job is not valid.',
        ),
      );
    }
    state = state.copyWith(phase: EditorPhase.saving, clearFailure: true);
    final result = await _repo.saveJob(state.draft, confirmed: confirmed);
    if (!ref.mounted) return JobSaveFailed(result.error ?? _unknown);
    if (result.isOk) {
      state = state.copyWith(phase: EditorPhase.ready, draft: result.value);
      return JobSaved(result.value!);
    }
    final error = result.error!;
    if (error.needsConfirmation) {
      state = state.copyWith(phase: EditorPhase.ready);
      return JobNeedsConfirmation(error, state.validation?.effects ?? const []);
    }
    state = state.copyWith(phase: EditorPhase.ready, failure: error);
    return JobSaveFailed(error);
  }

  static const _unknown = TaskFailure(
    kind: TaskFailureKind.other,
    code: 'UNKNOWN',
    message: 'The job could not be saved.',
  );
}
