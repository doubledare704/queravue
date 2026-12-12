import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:grpc/grpc.dart';

import '../../../core_client/core_connection.dart';
import '../../../core_client/core_providers.dart';
import '../../../core_client/gen/queravue/v1/compare.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/compare.pbenum.dart' as pbenum;
import '../../../core_client/gen/queravue/v1/design.pb.dart' as design;
import '../domain/compare_models.dart';
import '../domain/data_compare_models.dart';
import 'data_compare_mappers.dart';

abstract interface class CompareRepository {
  Stream<SchemaDiffEvent> startSchemaDiff(
    CompareSideRef source,
    CompareSideRef target,
  );

  Future<List<SchemaChangeRow>> loadChanges(String diffId);

  Future<MigrationPreview> buildMigration(String diffId, Set<String> changeIds);

  Future<MigrationOutcome> applyMigration(
    String diffId,
    Set<String> changeIds, {
    required bool confirmed,
    required Set<String> acknowledged,
  });

  Future<void> closeDiff(String diffId);

  Future<ProposedPairsResult> proposePairs(
    CompareSideRef source,
    CompareSideRef target,
  );

  Stream<DataDiffEvent> startDataDiff(
    CompareSideRef source,
    CompareSideRef target,
    List<TablePairConfig> pairs, {
    DataDiffOptionsModel options = const DataDiffOptionsModel(),
  });

  Future<DiffRowsPage> listDiffRows(
    String diffId, {
    required int pair,
    DiffRowKind kind = DiffRowKind.any,
    DiffRowKey? keyFilter,
    String pageToken = '',
    int pageSize = 100,
  });

  Future<List<RowPairData>> getRowPairs(
    String diffId, {
    required int pair,
    required List<DiffRowKey> keys,
  });

  Future<SyncScriptPreview> buildSyncScript(
    String diffId, {
    required List<SyncSelectionSpec> selections,
    SyncDirection direction = SyncDirection.sourceToTarget,
    required bool includeDeletes,
  });

  Stream<ApplySyncEvent> applySync(
    String diffId, {
    required List<SyncSelectionSpec> selections,
    SyncDirection direction = SyncDirection.sourceToTarget,
    required bool dryRun,
    required bool includeDeletes,
    required bool confirmed,
    int batchSize = 0,
  });
}

final compareRepositoryProvider = Provider<CompareRepository>((ref) {
  final supervisor = ref.watch(coreSupervisorProvider);
  return GrpcCompareRepository(() => supervisor.connection);
});

class GrpcCompareRepository implements CompareRepository {
  GrpcCompareRepository(this._connection);

  final CoreConnection? Function() _connection;

  static final _options = CallOptions(timeout: const Duration(minutes: 2));

  CoreConnection get _conn =>
      _connection() ?? (throw StateError('Core is not connected'));

  @override
  Stream<SchemaDiffEvent> startSchemaDiff(
    CompareSideRef source,
    CompareSideRef target,
  ) async* {
    final stream = _conn.compareService.startSchemaDiff(
      pb.StartSchemaDiffRequest(
        source: _side(source),
        target: _side(target),
        options: pb.SchemaDiffOptions(indexes: true, constraints: true),
      ),
    );
    try {
      await for (final event in stream) {
        switch (event.whichEvent()) {
          case pb.StartSchemaDiffResponse_Event.progress:
            yield SchemaDiffProgress(
              event.progress.step,
              event.progress.done.toInt(),
              event.progress.total.toInt(),
            );
          case pb.StartSchemaDiffResponse_Event.summary:
            yield SchemaDiffFinished(_summary(event.summary));
          case pb.StartSchemaDiffResponse_Event.error:
            throw _failure(event.error);
          case pb.StartSchemaDiffResponse_Event.notSet:
            break;
        }
      }
    } on GrpcError catch (e) {
      throw _grpcFailure(e);
    }
  }

  @override
  Future<List<SchemaChangeRow>> loadChanges(String diffId) async {
    final rows = <SchemaChangeRow>[];
    var token = '';
    do {
      final page = await _guardFuture(
        () => _conn.compareService.getSchemaDiff(
          pb.GetSchemaDiffRequest(diffId: diffId, pageToken: token),
          options: _options,
        ),
      );
      if (page.hasError()) throw _failure(page.error);
      rows.addAll(page.changes.map(schemaRow));
      token = page.nextPageToken;
    } while (token.isNotEmpty);
    return rows;
  }

  @override
  Future<MigrationPreview> buildMigration(
    String diffId,
    Set<String> changeIds,
  ) async {
    final response = await _guardFuture(
      () => _conn.compareService.buildMigration(
        pb.BuildMigrationRequest(
          diffId: diffId,
          selectedChangeIds: changeIds,
          direction:
              pbenum.MigrationDirection.MIGRATION_DIRECTION_SOURCE_TO_TARGET,
        ),
        options: _options,
      ),
    );
    if (response.hasError()) throw _failure(response.error);
    return MigrationPreview(
      statements: [
        for (final s in response.statements)
          MigrationStatement(
            sql: s.sql,
            summary: s.summary,
            destructive: s.destructive,
          ),
      ],
      warnings: response.warnings,
      addedChangeIds: response.addedChangeIds,
      transactional: response.transactional,
    );
  }

  @override
  Future<MigrationOutcome> applyMigration(
    String diffId,
    Set<String> changeIds, {
    required bool confirmed,
    required Set<String> acknowledged,
  }) async {
    final response = await _guardFuture(
      () => _conn.compareService.applyMigration(
        pb.ApplyMigrationRequest(
          diffId: diffId,
          selectedChangeIds: changeIds,
          direction:
              pbenum.MigrationDirection.MIGRATION_DIRECTION_SOURCE_TO_TARGET,
          confirmed: confirmed,
          acknowledgedChangeIds: acknowledged,
        ),
        options: CallOptions(timeout: const Duration(minutes: 10)),
      ),
    );
    if (response.hasError() && response.executed.toInt() == 0) {
      throw _failure(response.error);
    }
    return MigrationOutcome(
      executed: response.executed.toInt(),
      total: response.total.toInt(),
      error: response.hasError() ? _failure(response.error).toString() : null,
    );
  }

  @override
  Future<void> closeDiff(String diffId) async {
    await _guardFuture(
      () => _conn.compareService.closeDiff(
        pb.CloseDiffRequest(diffId: diffId),
        options: _options,
      ),
    );
  }

  @override
  Future<ProposedPairsResult> proposePairs(
    CompareSideRef source,
    CompareSideRef target,
  ) async {
    final response = await _guardFuture(
      () => _conn.compareService.proposeTablePairs(
        pb.ProposeTablePairsRequest(
          source: _side(source),
          target: _side(target),
        ),
        options: _options,
      ),
    );
    if (response.hasError()) throw failureFromProto(response.error);
    return ProposedPairsResult(
      pairs: [for (final p in response.pairs) tablePairFromProto(p)],
      refused: [for (final e in response.refused) failureFromProto(e)],
    );
  }

  @override
  Stream<DataDiffEvent> startDataDiff(
    CompareSideRef source,
    CompareSideRef target,
    List<TablePairConfig> pairs, {
    DataDiffOptionsModel options = const DataDiffOptionsModel(),
  }) async* {
    final stream = _conn.compareService.startDataDiff(
      pb.StartDataDiffRequest(
        source: _side(source),
        target: _side(target),
        pairs: pairs.map(tablePairToProto),
        options: pb.DataDiffOptions(
          diskCapBytes: Int64(options.diskCapBytes),
          throttleRowsPerSecond: options.throttleRowsPerSecond,
        ),
      ),
    );
    try {
      await for (final event in stream) {
        switch (event.whichEvent()) {
          case pb.StartDataDiffResponse_Event.progress:
            yield DataDiffProgressEvent(
              event.progress.pair,
              event.progress.sourceRows.toInt(),
              event.progress.targetRows.toInt(),
            );
          case pb.StartDataDiffResponse_Event.pairDone:
            yield DataDiffPairDoneEvent(pairCountsFromProto(event.pairDone));
          case pb.StartDataDiffResponse_Event.done:
            yield DataDiffDoneEvent(
              event.done.diffId,
              event.done.hasReadAt()
                  ? event.done.readAt.toDateTime()
                  : DateTime.now(),
            );
          case pb.StartDataDiffResponse_Event.error:
            throw failureFromProto(event.error);
          case pb.StartDataDiffResponse_Event.notSet:
            break;
        }
      }
    } on GrpcError catch (e) {
      throw _grpcFailure(e);
    } finally {
      unawaited(stream.cancel());
    }
  }

  @override
  Future<DiffRowsPage> listDiffRows(
    String diffId, {
    required int pair,
    DiffRowKind kind = DiffRowKind.any,
    DiffRowKey? keyFilter,
    String pageToken = '',
    int pageSize = 100,
  }) async {
    final response = await _guardFuture(
      () => _conn.compareService.listDiffRows(
        pb.ListDiffRowsRequest(
          diffId: diffId,
          pair: pair,
          kind: diffRowKindToProto(kind),
          keyFilter: keyFilter != null ? keyValuesToProto(keyFilter) : null,
          pageToken: pageToken,
          pageSize: pageSize,
        ),
        options: _options,
      ),
    );
    if (response.hasError()) throw failureFromProto(response.error);
    return DiffRowsPage(
      rows: [
        for (final r in response.rows)
          DiffRowRefModel(
            key: keyValuesFromProto(r.key),
            kind: diffRowKindFromProto(r.kind),
          ),
      ],
      nextPageToken: response.nextPageToken,
    );
  }

  @override
  Future<List<RowPairData>> getRowPairs(
    String diffId, {
    required int pair,
    required List<DiffRowKey> keys,
  }) async {
    final response = await _guardFuture(
      () => _conn.compareService.getRowPairs(
        pb.GetRowPairsRequest(
          diffId: diffId,
          pair: pair,
          keys: keys.map(keyValuesToProto),
        ),
        options: _options,
      ),
    );
    if (response.hasError()) throw failureFromProto(response.error);
    return [for (final p in response.pairs) rowPairFromProto(p)];
  }

  @override
  Future<SyncScriptPreview> buildSyncScript(
    String diffId, {
    required List<SyncSelectionSpec> selections,
    SyncDirection direction = SyncDirection.sourceToTarget,
    required bool includeDeletes,
  }) async {
    final response = await _guardFuture(
      () => _conn.compareService.buildSyncScript(
        pb.BuildSyncScriptRequest(
          diffId: diffId,
          selections: selections.map(syncSelectionToProto),
          direction: syncDirectionToProto(direction),
          includeDeletes: includeDeletes,
        ),
        options: _options,
      ),
    );
    if (response.hasError()) throw failureFromProto(response.error);
    return SyncScriptPreview(
      script: response.script,
      readAt: response.hasReadAt()
          ? response.readAt.toDateTime()
          : DateTime.now(),
      counts: pairCountsFromProto(response.counts),
    );
  }

  @override
  Stream<ApplySyncEvent> applySync(
    String diffId, {
    required List<SyncSelectionSpec> selections,
    SyncDirection direction = SyncDirection.sourceToTarget,
    required bool dryRun,
    required bool includeDeletes,
    required bool confirmed,
    int batchSize = 0,
  }) async* {
    final stream = _conn.compareService.applySync(
      pb.ApplySyncRequest(
        diffId: diffId,
        selections: selections.map(syncSelectionToProto),
        direction: syncDirectionToProto(direction),
        dryRun: dryRun,
        includeDeletes: includeDeletes,
        confirmed: confirmed,
        batchSize: batchSize,
      ),
      options: CallOptions(timeout: const Duration(minutes: 10)),
    );
    try {
      await for (final event in stream) {
        switch (event.whichEvent()) {
          case pb.ApplySyncResponse_Event.progress:
            yield ApplySyncProgressEvent(
              event.progress.committed.toInt(),
              event.progress.total.toInt(),
            );
          case pb.ApplySyncResponse_Event.result:
            final r = event.result;
            yield ApplySyncDoneEvent(
              ApplySyncOutcome(
                inserted: r.inserted.toInt(),
                updated: r.updated.toInt(),
                deleted: r.deleted.toInt(),
                conflicts: r.conflicts.toInt(),
                conflictKeys: [
                  for (final k in r.conflictKeys) keyValuesFromProto(k),
                ],
              ),
            );
          case pb.ApplySyncResponse_Event.error:
            throw failureFromProto(event.error);
          case pb.ApplySyncResponse_Event.notSet:
            break;
        }
      }
    } on GrpcError catch (e) {
      throw _grpcFailure(e);
    } finally {
      unawaited(stream.cancel());
    }
  }

  Future<T> _guardFuture<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on GrpcError catch (e) {
      throw _grpcFailure(e);
    }
  }
}

pb.CompareSide _side(CompareSideRef side) => pb.CompareSide(
  connectionId: side.connectionId,
  database: side.database,
  schema: side.schema,
);

CompareFailure _grpcFailure(GrpcError e) => CompareFailure(
  CompareErrorKind.unspecified,
  e.message ?? 'Compare failed (${e.codeName})',
);

CompareFailure _failure(pb.CompareError e) =>
    CompareFailure(_kind(e.kind), e.message, hint: e.hint);

CompareErrorKind _kind(pbenum.CompareErrorKind kind) => switch (kind) {
  pbenum.CompareErrorKind.COMPARE_ERROR_KIND_INVALID =>
    CompareErrorKind.invalid,
  pbenum.CompareErrorKind.COMPARE_ERROR_KIND_UNSUPPORTED =>
    CompareErrorKind.unsupported,
  pbenum.CompareErrorKind.COMPARE_ERROR_KIND_KEY_MISSING =>
    CompareErrorKind.keyMissing,
  pbenum.CompareErrorKind.COMPARE_ERROR_KIND_TYPES_NOT_COMPARABLE =>
    CompareErrorKind.typesNotComparable,
  pbenum.CompareErrorKind.COMPARE_ERROR_KIND_UNMAPPED_COLUMNS =>
    CompareErrorKind.unmappedColumns,
  pbenum.CompareErrorKind.COMPARE_ERROR_KIND_TOO_LARGE =>
    CompareErrorKind.tooLarge,
  pbenum.CompareErrorKind.COMPARE_ERROR_KIND_CONFIRMATION_REQUIRED =>
    CompareErrorKind.confirmationRequired,
  pbenum.CompareErrorKind.COMPARE_ERROR_KIND_CONFLICT =>
    CompareErrorKind.conflict,
  pbenum.CompareErrorKind.COMPARE_ERROR_KIND_PREFLIGHT_FAILED =>
    CompareErrorKind.preflightFailed,
  _ => CompareErrorKind.unspecified,
};

SchemaDiffSummary _summary(pb.SchemaDiffSummary s) => SchemaDiffSummary(
  diffId: s.diffId,
  changeCount: s.changeCount.toInt(),
  notMigrated: s.notMigrated,
  unsupportedObjects: {
    for (final e in s.unsupportedObjects.entries) e.key: e.value.toInt(),
  },
);

SchemaChangeRow schemaRow(pb.SchemaChangeItem item) => SchemaChangeRow(
  id: item.id,
  table: item.table.schema.isEmpty
      ? item.table.table
      : '${item.table.schema}.${item.table.table}',
  summary: item.hasChange() ? describeChange(item.change) : item.reason,
  risk: switch (item.risk) {
    pbenum.ChangeRisk.CHANGE_RISK_DESTRUCTIVE => ChangeRisk.destructive,
    pbenum.ChangeRisk.CHANGE_RISK_LOSSY => ChangeRisk.lossy,
    pbenum.ChangeRisk.CHANGE_RISK_UNSUPPORTED => ChangeRisk.unsupported,
    _ => ChangeRisk.safe,
  },
  reason: item.reason,
  breaksViews: item.breaksViews,
  dependsOn: item.dependsOn,
  possibleRenameWith: item.possibleRenameWith,
  column: switch (item.change.whichChange()) {
    design.SchemaChange_Change.addColumn => item.change.addColumn.column.name,
    design.SchemaChange_Change.dropColumn => item.change.dropColumn.name,
    _ => '',
  },
  dropsColumn:
      item.change.whichChange() == design.SchemaChange_Change.dropColumn,
);

String describeChange(design.SchemaChange change) => switch (change
    .whichChange()) {
  design.SchemaChange_Change.createTable => 'Create table',
  design.SchemaChange_Change.dropTable => 'Drop table',
  design.SchemaChange_Change.renameTable =>
    'Rename table to ${change.renameTable.newName}',
  design.SchemaChange_Change.addColumn =>
    'Add column ${change.addColumn.column.name} ${change.addColumn.column.typeName}',
  design.SchemaChange_Change.dropColumn =>
    'Drop column ${change.dropColumn.name}',
  design.SchemaChange_Change.renameColumn =>
    'Rename column ${change.renameColumn.from} to ${change.renameColumn.to}',
  design.SchemaChange_Change.alterColumn =>
    'Alter column ${change.alterColumn.after.name}: '
        '${change.alterColumn.before.typeName} to ${change.alterColumn.after.typeName}',
  design.SchemaChange_Change.addForeignKey =>
    'Add foreign key ${change.addForeignKey.foreignKey.name}',
  design.SchemaChange_Change.addUnique =>
    'Add unique ${change.addUnique.unique.name}',
  design.SchemaChange_Change.addCheck =>
    'Add check ${change.addCheck.check_1.name}',
  design.SchemaChange_Change.dropConstraint =>
    'Drop constraint ${change.dropConstraint.name}',
  design.SchemaChange_Change.addIndex =>
    'Add index ${change.addIndex.index.name}',
  design.SchemaChange_Change.dropIndex => 'Drop index ${change.dropIndex.name}',
  design.SchemaChange_Change.createCollection => 'Create collection',
  design.SchemaChange_Change.dropCollection => 'Drop collection',
  design.SchemaChange_Change.setValidation =>
    change.setValidation.rule.validator.isEmpty
        ? 'Remove validation'
        : 'Set validation',
  design.SchemaChange_Change.notSet => 'Change',
};
