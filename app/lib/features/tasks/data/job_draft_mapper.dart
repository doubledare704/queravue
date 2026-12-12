import 'package:fixnum/fixnum.dart';
import 'package:protobuf/well_known_types/google/protobuf/timestamp.pb.dart';

import '../../../core_client/gen/queravue/v1/query.pb.dart' as qpb;
import '../../../core_client/gen/queravue/v1/schema.pb.dart' as spb;
import '../../../core_client/gen/queravue/v1/table.pb.dart' as tpb;
import '../../../core_client/gen/queravue/v1/table.pbenum.dart' as tpbenum;
import '../../../core_client/gen/queravue/v1/tasks.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/tasks.pbenum.dart' as pbenum;
import '../../../core_client/gen/queravue/v1/transfer.pb.dart' as xpb;
import '../../../core_client/gen/queravue/v1/transfer.pbenum.dart' as xpbenum;
import '../../compare/data/data_compare_mappers.dart';
import '../../editor/domain/query_models.dart';
import '../../schema/domain/schema_models.dart';
import '../../table_view/data/table_repository.dart' show GrpcTableRepository;
import '../../table_view/domain/table_models.dart';
import '../../transfer/data/transfer_repository.dart';
import '../../transfer/domain/transfer_models.dart';
import '../../compare/data/data_compare_mappers.dart'
    show tablePairFromProto, tablePairToProto;
import '../domain/job_draft.dart';
import '../domain/sync_models.dart';
import '../domain/task_models.dart';

pb.Job draftToProto(JobDraft d) {
  final job = pb.Job(
    id: d.id,
    name: d.name.trim(),
    enabled: d.enabled,
    connectionId: d.connectionId,
    version: Int64(d.version),
    kind: switch (d.kind) {
      JobKind.script => pbenum.JobKind.JOB_KIND_SCRIPT,
      JobKind.export => pbenum.JobKind.JOB_KIND_EXPORT,
      JobKind.import => pbenum.JobKind.JOB_KIND_IMPORT,
      JobKind.compare => pbenum.JobKind.JOB_KIND_COMPARE,
      JobKind.sync => pbenum.JobKind.JOB_KIND_SYNC,
      JobKind.unspecified => pbenum.JobKind.JOB_KIND_UNSPECIFIED,
    },
    triggers: [for (final t in d.triggers) triggerToProto(t)],
    policy: _policyToProto(d.policy),
    notify: [
      for (final rule in d.notify)
        pb.NotifyRule(
          channelId: rule.channelId,
          events: [for (final e in rule.events) _eventToProto(e)],
        ),
    ],
  );
  switch (d.kind) {
    case JobKind.script:
      job.script = _scriptToProto(d.script);
    case JobKind.export:
      job.export = _exportToProto(d.export);
    case JobKind.import:
      job.import = _importToProto(d.import);
    case JobKind.compare:
      job.compare = _compareToProto(d);
    case JobKind.sync:
      job.sync = _syncToProto(d.sync);
    case JobKind.unspecified:
      break;
  }
  return job;
}

JobKind jobKindFromProto(pbenum.JobKind kind) => switch (kind) {
  pbenum.JobKind.JOB_KIND_SCRIPT => JobKind.script,
  pbenum.JobKind.JOB_KIND_EXPORT => JobKind.export,
  pbenum.JobKind.JOB_KIND_IMPORT => JobKind.import,
  pbenum.JobKind.JOB_KIND_COMPARE => JobKind.compare,
  pbenum.JobKind.JOB_KIND_SYNC => JobKind.sync,
  _ => JobKind.unspecified,
};

JobDraft draftFromProto(pb.Job j) {
  final kind = jobKindFromProto(j.kind);
  return JobDraft(
    id: j.id,
    version: j.version.toInt(),
    name: j.name,
    enabled: j.enabled,
    connectionId: j.connectionId.isEmpty && j.hasCompare()
        ? j.compare.sourceConnectionId
        : j.connectionId,
    kind: kind,
    script: j.hasScript() ? _scriptFromProto(j.script) : const ScriptDraft(),
    export: j.hasExport() ? _exportFromProto(j.export) : const ExportDraft(),
    import: j.hasImport() ? _importFromProto(j.import) : const ImportDraft(),
    compare: j.hasCompare()
        ? _compareFromProto(j.compare)
        : const CompareDraft(),
    sync: j.hasSync() ? _syncFromProto(j.sync) : const SyncDraft(),
    triggers: [for (final t in j.triggers) triggerFromProto(t)],
    policy: j.hasPolicy() ? _policyFromProto(j.policy) : const PolicyDraft(),
    notify: [
      for (final rule in j.notify)
        NotifyRuleDraft(
          channelId: rule.channelId,
          events: {for (final e in rule.events) ?_eventFromProto(e)},
        ),
    ],
  );
}

pb.SyncSpec _syncToProto(SyncDraft s) => pb.SyncSpec(
  sourceConnectionId: s.sourceConnectionId,
  targetConnectionId: s.targetConnectionId,
  tables: [for (final t in s.tables) tablePairToProto(t)],
  initialCopy: switch (s.initialCopy) {
    InitialCopyChoice.copy => pbenum.InitialCopyMode.INITIAL_COPY_MODE_COPY,
    InitialCopyChoice.reconcile =>
      pbenum.InitialCopyMode.INITIAL_COPY_MODE_RECONCILE,
    InitialCopyChoice.skip => pbenum.InitialCopyMode.INITIAL_COPY_MODE_SKIP,
  },
  retainedBytesLimit: Int64(s.retainedBytesLimit),
  replayDeletes: s.replayDeletes,
  sourceHandle: s.sourceHandle,
  allowUnboundedWal: s.allowUnboundedWal,
  lagLimitSeconds: s.lagLimitSeconds,
);

SyncDraft _syncFromProto(pb.SyncSpec s) => SyncDraft(
  sourceConnectionId: s.sourceConnectionId,
  targetConnectionId: s.targetConnectionId,
  tables: [for (final t in s.tables) tablePairFromProto(t)],
  initialCopy: switch (s.initialCopy) {
    pbenum.InitialCopyMode.INITIAL_COPY_MODE_RECONCILE =>
      InitialCopyChoice.reconcile,
    pbenum.InitialCopyMode.INITIAL_COPY_MODE_SKIP => InitialCopyChoice.skip,
    _ => InitialCopyChoice.copy,
  },
  retainedBytesLimit: s.retainedBytesLimit.toInt(),
  replayDeletes: s.replayDeletes,
  sourceHandle: s.sourceHandle,
  allowUnboundedWal: s.allowUnboundedWal,
  lagLimitSeconds: s.lagLimitSeconds,
);

pb.Trigger triggerToProto(TriggerModel t) {
  final trigger = pb.Trigger(id: t.id, enabled: t.enabled);
  switch (t.kind) {
    case TriggerKind.cron:
      trigger.cron = pb.CronSchedule(
        expression: t.expression.trim(),
        timeZone: t.timeZone.trim(),
      );
    case TriggerKind.interval:
      trigger.interval = pb.IntervalSchedule(
        everySeconds: t.everySeconds,
        anchor: Timestamp.fromDateTime((t.at ?? DateTime.now()).toUtc()),
      );
    case TriggerKind.once:
      trigger.once = pb.OnceSchedule(
        at: Timestamp.fromDateTime((t.at ?? DateTime.now()).toUtc()),
      );
  }
  return trigger;
}

TriggerModel triggerFromProto(pb.Trigger t) => switch (t.whichSchedule()) {
  pb.Trigger_Schedule.interval => TriggerModel(
    id: t.id,
    enabled: t.enabled,
    kind: TriggerKind.interval,
    everySeconds: t.interval.everySeconds,
    at: t.interval.hasAnchor() ? t.interval.anchor.toDateTime() : null,
  ),
  pb.Trigger_Schedule.once => TriggerModel(
    id: t.id,
    enabled: t.enabled,
    kind: TriggerKind.once,
    at: t.once.hasAt() ? t.once.at.toDateTime() : null,
  ),
  _ => TriggerModel(
    id: t.id,
    enabled: t.enabled,
    kind: TriggerKind.cron,
    expression: t.cron.expression,
    timeZone: t.cron.timeZone,
  ),
};

pb.CompareSpec _compareToProto(JobDraft d) => pb.CompareSpec(
  sourceConnectionId: d.connectionId,
  targetConnectionId: d.compare.targetConnectionId,
  sourceDatabase: d.compare.sourceDatabase,
  targetDatabase: d.compare.targetDatabase,
  schema: d.compare.schema,
  data: d.compare.data,
  pairs: d.compare.pairs.map(tablePairToProto),
  driftThreshold: Int64(d.compare.driftThreshold),
  notifyOnDrift: d.compare.notifyOnDrift,
);

CompareDraft _compareFromProto(pb.CompareSpec c) => CompareDraft(
  targetConnectionId: c.targetConnectionId,
  sourceDatabase: c.sourceDatabase,
  targetDatabase: c.targetDatabase,
  schema: c.schema,
  data: c.data,
  pairs: c.pairs.map(tablePairFromProto).toList(),
  driftThreshold: c.driftThreshold.toInt(),
  notifyOnDrift: c.notifyOnDrift,
);

pb.ScriptSpec _scriptToProto(ScriptDraft s) {
  final spec = pb.ScriptSpec(allowWrites: s.allowWrites);
  if (s.fromFile) {
    spec.file = pb.WorkspaceFileRef(rootId: s.rootId, path: s.path);
  } else {
    spec.inlineText = s.inlineText;
  }
  return spec;
}

ScriptDraft _scriptFromProto(pb.ScriptSpec s) => ScriptDraft(
  rootId: s.hasFile() ? s.file.rootId : '',
  path: s.hasFile() ? s.file.path : '',
  inlineText: s.hasInlineText() ? s.inlineText : '',
  fromFile: s.hasFile(),
  allowWrites: s.allowWrites,
);

pb.ExportSpec _exportToProto(ExportDraft e) {
  final source = pb.ExportSource();
  switch (e.source) {
    case TableSourceDraft(
      :final table,
      :final columns,
      :final filter,
      :final sort,
    ):
      source.table = pb.ExportTableSource(
        table: spb.TableRef(
          database: table.database,
          schema: table.schema,
          table: table.table,
        ),
        columns: columns,
        filter: GrpcTableRepository.tableFilterToProto(filter),
        sort: [for (final s in sort) GrpcTableRepository.sortClauseToProto(s)],
      );
    case CollectionSourceDraft():
      final c = e.source! as CollectionSourceDraft;
      source.collection = pb.ExportCollectionSource(
        collection: xpb.CollectionRef(
          database: c.database,
          collection: c.collection,
        ),
        filterEjson: c.filterEjson,
        projectionEjson: c.projectionEjson,
        sortEjson: c.sortEjson,
        fieldPaths: c.fieldPaths,
      );
    case SavedQuerySourceDraft(:final rootId, :final path):
      source.savedQuery = pb.WorkspaceFileRef(rootId: rootId, path: path);
    case null:
      break;
  }
  return pb.ExportSpec(
    source: source,
    options: xpb.ExportOptions(
      format: transferFormatToProto(e.format),
      formatOptions: formatOptionsToProto(e.options),
    ),
    outputRootId: e.outputRootId,
    nameTemplate: e.nameTemplate,
    keepLastN: e.keepLastN,
  );
}

ExportDraft _exportFromProto(pb.ExportSpec e) {
  final ExportSourceDraft? source = switch (e.source.whichSource()) {
    pb.ExportSource_Source.table => TableSourceDraft(
      table: TableRef(
        database: e.source.table.table.database,
        schema: e.source.table.table.schema,
        table: e.source.table.table.table,
      ),
      columns: List.of(e.source.table.columns),
      filter: e.source.table.hasFilter()
          ? _filterFromProto(e.source.table.filter)
          : const TableFilter(),
      sort: [for (final s in e.source.table.sort) _sortFromProto(s)],
    ),
    pb.ExportSource_Source.collection => CollectionSourceDraft(
      database: e.source.collection.collection.database,
      collection: e.source.collection.collection.collection,
      filterEjson: e.source.collection.filterEjson,
      projectionEjson: e.source.collection.projectionEjson,
      sortEjson: e.source.collection.sortEjson,
      fieldPaths: List.of(e.source.collection.fieldPaths),
    ),
    pb.ExportSource_Source.savedQuery => SavedQuerySourceDraft(
      rootId: e.source.savedQuery.rootId,
      path: e.source.savedQuery.path,
    ),
    pb.ExportSource_Source.notSet => null,
  };
  return ExportDraft(
    source: source,
    format: transferFormatFromProto(e.options.format) ?? TransferFormat.csv,
    options: formatOptionsFromProto(e.options.formatOptions),
    outputRootId: e.outputRootId,
    nameTemplate: e.nameTemplate,
    keepLastN: e.keepLastN,
  );
}

TableFilter _filterFromProto(tpb.TableFilter f) =>
    TableFilter(root: _groupFromProto(f.root), rawWhere: f.rawWhere);

FilterGroup _groupFromProto(tpb.FilterGroup g) => FilterGroup(
  op: g.op == tpbenum.LogicalOp.LOGICAL_OP_OR ? LogicalOp.or : LogicalOp.and,
  conditions: [
    for (final c in g.conditions)
      FilterCondition(
        column: c.column,
        op: _filterOpFromProto(c.op),
        values: [for (final v in c.values) v.textValue],
      ),
  ],
  groups: [for (final sub in g.groups) _groupFromProto(sub)],
);

FilterOp _filterOpFromProto(tpbenum.FilterOp op) => switch (op) {
  tpbenum.FilterOp.FILTER_OP_NOT_EQUALS => FilterOp.notEquals,
  tpbenum.FilterOp.FILTER_OP_LESS_THAN => FilterOp.lessThan,
  tpbenum.FilterOp.FILTER_OP_LESS_THAN_OR_EQUAL => FilterOp.lessThanOrEqual,
  tpbenum.FilterOp.FILTER_OP_GREATER_THAN => FilterOp.greaterThan,
  tpbenum.FilterOp.FILTER_OP_GREATER_THAN_OR_EQUAL =>
    FilterOp.greaterThanOrEqual,
  tpbenum.FilterOp.FILTER_OP_LIKE => FilterOp.like,
  tpbenum.FilterOp.FILTER_OP_ILIKE => FilterOp.ilike,
  tpbenum.FilterOp.FILTER_OP_IN => FilterOp.inList,
  tpbenum.FilterOp.FILTER_OP_IS_NULL => FilterOp.isNull,
  tpbenum.FilterOp.FILTER_OP_IS_NOT_NULL => FilterOp.isNotNull,
  tpbenum.FilterOp.FILTER_OP_BETWEEN => FilterOp.between,
  _ => FilterOp.equals,
};

SortClause _sortFromProto(tpb.SortClause s) => SortClause(
  column: s.column,
  direction: s.direction == tpbenum.SortDirection.SORT_DIRECTION_DESC
      ? SortDirection.desc
      : SortDirection.asc,
  nulls: switch (s.nulls) {
    tpbenum.NullsOrder.NULLS_ORDER_FIRST => NullsOrder.first,
    tpbenum.NullsOrder.NULLS_ORDER_LAST => NullsOrder.last,
    _ => NullsOrder.unspecified,
  },
);

pb.ImportSpec _importToProto(ImportDraft i) {
  final target = pb.ImportTarget();
  switch (i.target) {
    case ExistingTableTarget(:final table):
      target.existingTable = spb.TableRef(
        database: table.database,
        schema: table.schema,
        table: table.table,
      );
    case NewTableTarget(:final table, :final columns):
      target.newTable = xpb.NewTable(
        table: spb.TableRef(
          database: table.database,
          schema: table.schema,
          table: table.table,
        ),
        columns: [
          for (final c in columns)
            spb.ColumnDetails(
              name: c.name,
              typeName: c.typeName,
              kind: columnKindToProto(c.kind),
              nullable: c.nullable,
            ),
        ],
      );
    case CollectionTarget(:final database, :final collection):
      target.collection = xpb.CollectionRef(
        database: database,
        collection: collection,
      );
    case null:
      break;
  }
  return pb.ImportSpec(
    inputRootId: i.inputRootId,
    path: i.path,
    format: transferFormatToProto(i.format),
    formatOptions: formatOptionsToProto(i.options),
    target: target,
    mappings: [
      for (final m in i.mappings)
        xpb.ColumnMapping(
          sourceIndex: m.sourceIndex,
          targetColumn: m.targetColumn,
        ),
    ],
    errorPolicy: i.errorPolicy == ImportErrorPolicy.skip
        ? xpbenum.ImportErrorPolicy.IMPORT_ERROR_POLICY_SKIP
        : xpbenum.ImportErrorPolicy.IMPORT_ERROR_POLICY_STOP,
    maxRowErrors: i.maxRowErrors,
    missingFile: i.missingFile == MissingFileChoice.skip
        ? pbenum.MissingFilePolicy.MISSING_FILE_POLICY_SKIP
        : pbenum.MissingFilePolicy.MISSING_FILE_POLICY_FAIL,
  );
}

ImportDraft _importFromProto(pb.ImportSpec i) {
  final ImportTarget? target = switch (i.target.whichTarget()) {
    pb.ImportTarget_Target.existingTable => ExistingTableTarget(
      _tableRef(i.target.existingTable),
    ),
    pb.ImportTarget_Target.newTable => NewTableTarget(
      _tableRef(i.target.newTable.table),
      [
        for (final c in i.target.newTable.columns)
          NewTableColumn(
            name: c.name,
            typeName: c.typeName,
            kind: _columnKind(c.kind),
            nullable: c.nullable,
          ),
      ],
    ),
    pb.ImportTarget_Target.collection => CollectionTarget(
      database: i.target.collection.database,
      collection: i.target.collection.collection,
    ),
    pb.ImportTarget_Target.notSet => null,
  };
  return ImportDraft(
    inputRootId: i.inputRootId,
    path: i.path,
    format: transferFormatFromProto(i.format) ?? TransferFormat.csv,
    options: formatOptionsFromProto(i.formatOptions),
    target: target,
    mappings: [
      for (final m in i.mappings) ColumnMapping(m.sourceIndex, m.targetColumn),
    ],
    errorPolicy:
        i.errorPolicy == xpbenum.ImportErrorPolicy.IMPORT_ERROR_POLICY_SKIP
        ? ImportErrorPolicy.skip
        : ImportErrorPolicy.stop,
    maxRowErrors: i.maxRowErrors,
    missingFile:
        i.missingFile == pbenum.MissingFilePolicy.MISSING_FILE_POLICY_SKIP
        ? MissingFileChoice.skip
        : MissingFileChoice.fail,
  );
}

TableRef _tableRef(spb.TableRef t) =>
    TableRef(database: t.database, schema: t.schema, table: t.table);

ColumnKind _columnKind(qpb.ValueKind kind) => switch (kind) {
  qpb.ValueKind.VALUE_KIND_BOOL => ColumnKind.boolean,
  qpb.ValueKind.VALUE_KIND_INT => ColumnKind.integer,
  qpb.ValueKind.VALUE_KIND_FLOAT => ColumnKind.float,
  qpb.ValueKind.VALUE_KIND_DECIMAL => ColumnKind.decimal,
  qpb.ValueKind.VALUE_KIND_TEXT => ColumnKind.text,
  qpb.ValueKind.VALUE_KIND_BYTES => ColumnKind.bytes,
  qpb.ValueKind.VALUE_KIND_TIMESTAMPTZ => ColumnKind.timestamptz,
  qpb.ValueKind.VALUE_KIND_JSON => ColumnKind.json,
  qpb.ValueKind.VALUE_KIND_UUID => ColumnKind.uuid,
  qpb.ValueKind.VALUE_KIND_ARRAY => ColumnKind.array,
  _ => ColumnKind.unknown,
};

pb.JobPolicy _policyToProto(PolicyDraft p) => pb.JobPolicy(
  overlap: p.overlap == OverlapChoice.queue
      ? pbenum.OverlapPolicy.OVERLAP_POLICY_QUEUE
      : pbenum.OverlapPolicy.OVERLAP_POLICY_SKIP,
  timeoutSeconds: p.timeoutSeconds,
  retry: pb.RetryPolicy(
    maxAttempts: p.maxAttempts,
    initialBackoffSeconds: p.initialBackoffSeconds,
  ),
  catchUp: p.catchUp == CatchUpChoice.skip
      ? pbenum.CatchUpPolicy.CATCH_UP_POLICY_SKIP
      : pbenum.CatchUpPolicy.CATCH_UP_POLICY_RUN_ONCE,
  catchUpWindowSeconds: p.catchUpWindowSeconds,
);

PolicyDraft _policyFromProto(pb.JobPolicy p) => PolicyDraft(
  overlap: p.overlap == pbenum.OverlapPolicy.OVERLAP_POLICY_QUEUE
      ? OverlapChoice.queue
      : OverlapChoice.skip,
  timeoutSeconds: p.timeoutSeconds == 0
      ? defaultTimeoutSeconds
      : p.timeoutSeconds,
  maxAttempts: p.retry.maxAttempts == 0 ? 1 : p.retry.maxAttempts,
  initialBackoffSeconds: p.retry.initialBackoffSeconds == 0
      ? 30
      : p.retry.initialBackoffSeconds,
  catchUp: p.catchUp == pbenum.CatchUpPolicy.CATCH_UP_POLICY_SKIP
      ? CatchUpChoice.skip
      : CatchUpChoice.runOnce,
  catchUpWindowSeconds: p.catchUpWindowSeconds == 0
      ? defaultCatchUpWindowSeconds
      : p.catchUpWindowSeconds,
);

pbenum.NotifyEvent _eventToProto(NotifyEvent e) => switch (e) {
  NotifyEvent.failure => pbenum.NotifyEvent.NOTIFY_EVENT_FAILURE,
  NotifyEvent.success => pbenum.NotifyEvent.NOTIFY_EVENT_SUCCESS,
  NotifyEvent.missed => pbenum.NotifyEvent.NOTIFY_EVENT_MISSED,
};

NotifyEvent? _eventFromProto(pbenum.NotifyEvent e) => switch (e) {
  pbenum.NotifyEvent.NOTIFY_EVENT_FAILURE => NotifyEvent.failure,
  pbenum.NotifyEvent.NOTIFY_EVENT_SUCCESS => NotifyEvent.success,
  pbenum.NotifyEvent.NOTIFY_EVENT_MISSED => NotifyEvent.missed,
  _ => null,
};

ChannelModel channelFromProto(pb.Channel c) => ChannelModel(
  id: c.id,
  name: c.name,
  type: channelTypeFromProto(c.kind),
  includeErrorMessage: c.includeErrorMessage,
  hasUrl: c.hasUrl,
  hasHeaders: c.hasHeaders,
  hasSigningSecret: c.hasSigningSecret,
);

ChannelType channelTypeFromProto(pbenum.ChannelKind k) => switch (k) {
  pbenum.ChannelKind.CHANNEL_KIND_WEBHOOK => ChannelType.webhook,
  pbenum.ChannelKind.CHANNEL_KIND_SLACK => ChannelType.slack,
  _ => ChannelType.desktop,
};

pbenum.ChannelKind channelTypeToProto(ChannelType t) => switch (t) {
  ChannelType.desktop => pbenum.ChannelKind.CHANNEL_KIND_DESKTOP,
  ChannelType.webhook => pbenum.ChannelKind.CHANNEL_KIND_WEBHOOK,
  ChannelType.slack => pbenum.ChannelKind.CHANNEL_KIND_SLACK,
};

JobValidationModel validationFromProto(
  pb.ValidateJobResponse r,
  TaskFailure Function(pb.TaskError) failure,
) => JobValidationModel(
  errors: [for (final e in r.errors) failure(e)],
  effects: List.of(r.effects),
  needsConfirmation: r.needsConfirmation,
  newTableDdl: r.newTableDdl,
);
