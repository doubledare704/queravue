import 'package:flutter/foundation.dart';

import '../../compare/domain/data_compare_models.dart';
import '../../schema/domain/schema_models.dart';
import '../../table_view/domain/table_models.dart';
import '../../transfer/domain/transfer_models.dart';
import 'sync_models.dart';
import 'task_models.dart';

enum OverlapChoice { skip, queue }

enum CatchUpChoice { skip, runOnce }

enum MissingFileChoice { fail, skip }

enum NotifyEvent { failure, success, missed }

enum ChannelType { desktop, webhook, slack }

const int defaultTimeoutSeconds = 3600;
const int minTimeoutSeconds = 10;
const int maxTimeoutSeconds = 86400;
const int defaultCatchUpWindowSeconds = 21600;
const int minIntervalSeconds = 60;
const int maxTriggers = 8;
const String defaultNameTemplate = '{job}-{datetime}.{ext}';

@immutable
class ScriptDraft {
  const ScriptDraft({
    this.rootId = '',
    this.path = '',
    this.inlineText = '',
    this.fromFile = false,
    this.allowWrites = false,
  });

  final String rootId;
  final String path;
  final String inlineText;
  final bool fromFile;
  final bool allowWrites;

  ScriptDraft copyWith({
    String? rootId,
    String? path,
    String? inlineText,
    bool? fromFile,
    bool? allowWrites,
  }) => ScriptDraft(
    rootId: rootId ?? this.rootId,
    path: path ?? this.path,
    inlineText: inlineText ?? this.inlineText,
    fromFile: fromFile ?? this.fromFile,
    allowWrites: allowWrites ?? this.allowWrites,
  );

  bool get hasSource =>
      fromFile ? path.isNotEmpty : inlineText.trim().isNotEmpty;
}

sealed class ExportSourceDraft {
  const ExportSourceDraft();
}

@immutable
class TableSourceDraft extends ExportSourceDraft {
  const TableSourceDraft({
    required this.table,
    this.columns = const [],
    this.filter = const TableFilter(),
    this.sort = const [],
  });

  final TableRef table;
  final List<String> columns;
  final TableFilter filter;
  final List<SortClause> sort;
}

@immutable
class CollectionSourceDraft extends ExportSourceDraft {
  const CollectionSourceDraft({
    required this.database,
    required this.collection,
    this.filterEjson = '',
    this.projectionEjson = '',
    this.sortEjson = '',
    this.fieldPaths = const [],
  });

  final String database;
  final String collection;
  final String filterEjson;
  final String projectionEjson;
  final String sortEjson;
  final List<String> fieldPaths;
}

@immutable
class SavedQuerySourceDraft extends ExportSourceDraft {
  const SavedQuerySourceDraft({this.rootId = '', this.path = ''});

  final String rootId;
  final String path;
}

@immutable
class ExportDraft {
  const ExportDraft({
    this.source,
    this.format = TransferFormat.csv,
    this.options = const FormatOptions(),
    this.outputRootId = '',
    this.nameTemplate = defaultNameTemplate,
    this.keepLastN = 0,
  });

  final ExportSourceDraft? source;
  final TransferFormat format;
  final FormatOptions options;
  final String outputRootId;
  final String nameTemplate;
  final int keepLastN;

  ExportDraft copyWith({
    ExportSourceDraft? source,
    TransferFormat? format,
    FormatOptions? options,
    String? outputRootId,
    String? nameTemplate,
    int? keepLastN,
  }) => ExportDraft(
    source: source ?? this.source,
    format: format ?? this.format,
    options: options ?? this.options,
    outputRootId: outputRootId ?? this.outputRootId,
    nameTemplate: nameTemplate ?? this.nameTemplate,
    keepLastN: keepLastN ?? this.keepLastN,
  );
}

@immutable
class ImportDraft {
  const ImportDraft({
    this.inputRootId = '',
    this.path = '',
    this.format = TransferFormat.csv,
    this.options = const FormatOptions(),
    this.target,
    this.mappings = const [],
    this.errorPolicy = ImportErrorPolicy.stop,
    this.maxRowErrors = 0,
    this.missingFile = MissingFileChoice.fail,
  });

  final String inputRootId;
  final String path;
  final TransferFormat format;
  final FormatOptions options;
  final ImportTarget? target;
  final List<ColumnMapping> mappings;
  final ImportErrorPolicy errorPolicy;
  final int maxRowErrors;
  final MissingFileChoice missingFile;

  ImportDraft copyWith({
    String? inputRootId,
    String? path,
    TransferFormat? format,
    FormatOptions? options,
    ImportTarget? target,
    List<ColumnMapping>? mappings,
    ImportErrorPolicy? errorPolicy,
    int? maxRowErrors,
    MissingFileChoice? missingFile,
  }) => ImportDraft(
    inputRootId: inputRootId ?? this.inputRootId,
    path: path ?? this.path,
    format: format ?? this.format,
    options: options ?? this.options,
    target: target ?? this.target,
    mappings: mappings ?? this.mappings,
    errorPolicy: errorPolicy ?? this.errorPolicy,
    maxRowErrors: maxRowErrors ?? this.maxRowErrors,
    missingFile: missingFile ?? this.missingFile,
  );
}

@immutable
class CompareDraft {
  const CompareDraft({
    this.targetConnectionId = '',
    this.sourceDatabase = '',
    this.targetDatabase = '',
    this.schema = true,
    this.data = false,
    this.pairs = const [],
    this.driftThreshold = 0,
    this.notifyOnDrift = true,
  });

  final String targetConnectionId;
  final String sourceDatabase;
  final String targetDatabase;
  final bool schema;
  final bool data;
  final List<TablePairConfig> pairs;
  final int driftThreshold;
  final bool notifyOnDrift;

  CompareDraft copyWith({
    String? targetConnectionId,
    String? sourceDatabase,
    String? targetDatabase,
    List<TablePairConfig>? pairs,
    bool? schema,
    bool? data,
    int? driftThreshold,
    bool? notifyOnDrift,
  }) => CompareDraft(
    targetConnectionId: targetConnectionId ?? this.targetConnectionId,
    sourceDatabase: sourceDatabase ?? this.sourceDatabase,
    targetDatabase: targetDatabase ?? this.targetDatabase,
    schema: schema ?? this.schema,
    data: data ?? this.data,
    pairs: pairs ?? this.pairs,
    driftThreshold: driftThreshold ?? this.driftThreshold,
    notifyOnDrift: notifyOnDrift ?? this.notifyOnDrift,
  );
}

@immutable
class PolicyDraft {
  const PolicyDraft({
    this.overlap = OverlapChoice.skip,
    this.timeoutSeconds = defaultTimeoutSeconds,
    this.maxAttempts = 1,
    this.initialBackoffSeconds = 30,
    this.catchUp = CatchUpChoice.runOnce,
    this.catchUpWindowSeconds = defaultCatchUpWindowSeconds,
  });

  final OverlapChoice overlap;
  final int timeoutSeconds;
  final int maxAttempts;
  final int initialBackoffSeconds;
  final CatchUpChoice catchUp;
  final int catchUpWindowSeconds;

  PolicyDraft copyWith({
    OverlapChoice? overlap,
    int? timeoutSeconds,
    int? maxAttempts,
    int? initialBackoffSeconds,
    CatchUpChoice? catchUp,
    int? catchUpWindowSeconds,
  }) => PolicyDraft(
    overlap: overlap ?? this.overlap,
    timeoutSeconds: timeoutSeconds ?? this.timeoutSeconds,
    maxAttempts: maxAttempts ?? this.maxAttempts,
    initialBackoffSeconds: initialBackoffSeconds ?? this.initialBackoffSeconds,
    catchUp: catchUp ?? this.catchUp,
    catchUpWindowSeconds: catchUpWindowSeconds ?? this.catchUpWindowSeconds,
  );
}

@immutable
class NotifyRuleDraft {
  const NotifyRuleDraft({required this.channelId, required this.events});

  final String channelId;
  final Set<NotifyEvent> events;
}

@immutable
class JobDraft {
  const JobDraft({
    this.id = '',
    this.version = 0,
    this.name = '',
    this.enabled = true,
    this.connectionId = '',
    this.kind = JobKind.script,
    this.script = const ScriptDraft(),
    this.export = const ExportDraft(),
    this.import = const ImportDraft(),
    this.compare = const CompareDraft(),
    this.sync = const SyncDraft(),
    this.triggers = const [],
    this.policy = const PolicyDraft(),
    this.notify = const [],
  });

  final String id;
  final int version;
  final String name;
  final bool enabled;
  final String connectionId;
  final JobKind kind;
  final ScriptDraft script;
  final ExportDraft export;
  final ImportDraft import;
  final CompareDraft compare;
  final SyncDraft sync;
  final List<TriggerModel> triggers;
  final PolicyDraft policy;
  final List<NotifyRuleDraft> notify;

  bool get isNew => id.isEmpty;

  JobDraft copyWith({
    String? id,
    int? version,
    String? name,
    bool? enabled,
    String? connectionId,
    JobKind? kind,
    ScriptDraft? script,
    ExportDraft? export,
    ImportDraft? import,
    CompareDraft? compare,
    SyncDraft? sync,
    List<TriggerModel>? triggers,
    PolicyDraft? policy,
    List<NotifyRuleDraft>? notify,
  }) => JobDraft(
    id: id ?? this.id,
    version: version ?? this.version,
    name: name ?? this.name,
    enabled: enabled ?? this.enabled,
    connectionId: connectionId ?? this.connectionId,
    kind: kind ?? this.kind,
    script: script ?? this.script,
    export: export ?? this.export,
    import: import ?? this.import,
    compare: compare ?? this.compare,
    sync: sync ?? this.sync,
    triggers: triggers ?? this.triggers,
    policy: policy ?? this.policy,
    notify: notify ?? this.notify,
  );
}

@immutable
class TaskCapabilitiesModel {
  const TaskCapabilitiesModel({
    this.jobKinds = const [],
    this.channelTypes = const [],
    this.suggestedTimeZone = '',
    this.maxTriggers = 8,
    this.minIntervalSeconds = 60,
  });

  final List<JobKind> jobKinds;
  final List<ChannelType> channelTypes;
  final String suggestedTimeZone;
  final int maxTriggers;
  final int minIntervalSeconds;

  bool offers(JobKind kind) => jobKinds.contains(kind);
}

@immutable
class ChannelModel {
  const ChannelModel({
    required this.id,
    required this.name,
    required this.type,
    this.includeErrorMessage = false,
    this.hasUrl = false,
    this.hasHeaders = false,
    this.hasSigningSecret = false,
  });

  final String id;
  final String name;
  final ChannelType type;
  final bool includeErrorMessage;
  final bool hasUrl;
  final bool hasHeaders;
  final bool hasSigningSecret;
}

@immutable
class ChannelSecretsInput {
  const ChannelSecretsInput({
    this.url = '',
    this.signingSecret = '',
    this.clear = false,
  });

  final String url;
  final String signingSecret;
  final bool clear;
}

@immutable
class OutputRootModel {
  const OutputRootModel({
    required this.id,
    required this.name,
    required this.path,
  });

  final String id;
  final String name;
  final String path;
}

@immutable
class ScheduleFireModel {
  const ScheduleFireModel({
    required this.triggerId,
    required this.at,
    required this.utcOffsetSeconds,
    required this.localText,
  });

  final String triggerId;
  final DateTime at;
  final int utcOffsetSeconds;
  final String localText;
}

@immutable
class SchedulePreviewModel {
  const SchedulePreviewModel({
    this.fires = const [],
    this.error,
    this.errorPosition = 0,
  });

  final List<ScheduleFireModel> fires;
  final TaskFailure? error;
  final int errorPosition;
}

@immutable
class JobValidationModel {
  const JobValidationModel({
    this.errors = const [],
    this.effects = const [],
    this.needsConfirmation = false,
    this.newTableDdl = '',
  });

  final List<TaskFailure> errors;
  final List<String> effects;
  final bool needsConfirmation;
  final String newTableDdl;

  bool get isValid => errors.isEmpty;
}
