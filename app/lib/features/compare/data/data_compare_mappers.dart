import '../../../core_client/gen/queravue/v1/compare.pb.dart' as pb;
import '../../../core_client/gen/queravue/v1/compare.pbenum.dart' as pbenum;
import '../../../core_client/gen/queravue/v1/schema.pb.dart' as schema;
import '../domain/compare_models.dart';
import '../domain/data_compare_models.dart';

CompareFailure failureFromProto(pb.CompareError e) =>
    CompareFailure(errorKindFromProto(e.kind), e.message, hint: e.hint);

CompareErrorKind errorKindFromProto(pbenum.CompareErrorKind kind) =>
    switch (kind) {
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

TableRefModel tableRefFromProto(schema.TableRef t) =>
    TableRefModel(database: t.database, schema: t.schema, table: t.table);

schema.TableRef tableRefToProto(TableRefModel t) =>
    schema.TableRef(database: t.database, schema: t.schema, table: t.table);

TablePairConfig tablePairFromProto(pb.TablePair p) => TablePairConfig(
  source: tableRefFromProto(p.source),
  target: tableRefFromProto(p.target),
  keyColumns: List.of(p.keyColumns),
  columnMap: Map.of(p.columnMap),
  ignoredColumns: List.of(p.ignoredColumns),
  ignoredTargetColumns: List.of(p.ignoredTargetColumns),
  tolerances: Map.of(p.tolerances),
);

pb.TablePair tablePairToProto(TablePairConfig p) => pb.TablePair(
  source: tableRefToProto(p.source),
  target: tableRefToProto(p.target),
  keyColumns: p.keyColumns,
  columnMap: p.columnMap.entries,
  ignoredColumns: p.ignoredColumns,
  ignoredTargetColumns: p.ignoredTargetColumns,
  tolerances: p.tolerances.entries,
);

PairCountsModel pairCountsFromProto(pb.PairCounts c) => PairCountsModel(
  pair: c.pair,
  onlySource: c.onlySource.toInt(),
  onlyTarget: c.onlyTarget.toInt(),
  changed: c.changed.toInt(),
  same: c.same.toInt(),
  columnsCompared: c.columnsCompared,
  columnsTotal: c.columnsTotal,
  warnings: List.of(c.warnings),
);

pbenum.DiffRowKind diffRowKindToProto(DiffRowKind kind) => switch (kind) {
  DiffRowKind.any => pbenum.DiffRowKind.DIFF_ROW_KIND_UNSPECIFIED,
  DiffRowKind.onlySource => pbenum.DiffRowKind.DIFF_ROW_KIND_ONLY_SOURCE,
  DiffRowKind.onlyTarget => pbenum.DiffRowKind.DIFF_ROW_KIND_ONLY_TARGET,
  DiffRowKind.changed => pbenum.DiffRowKind.DIFF_ROW_KIND_CHANGED,
};

DiffRowKind diffRowKindFromProto(pbenum.DiffRowKind kind) => switch (kind) {
  pbenum.DiffRowKind.DIFF_ROW_KIND_ONLY_SOURCE => DiffRowKind.onlySource,
  pbenum.DiffRowKind.DIFF_ROW_KIND_ONLY_TARGET => DiffRowKind.onlyTarget,
  pbenum.DiffRowKind.DIFF_ROW_KIND_CHANGED => DiffRowKind.changed,
  _ => DiffRowKind.any,
};

pb.KeyValues keyValuesToProto(DiffRowKey key) =>
    pb.KeyValues(values: key.values);

DiffRowKey keyValuesFromProto(pb.KeyValues kv) =>
    DiffRowKey(List.of(kv.values));

RowSideData rowSideFromProto(pb.RowSide side) => RowSideData(
  present: side.present,
  columns: List.of(side.columns),
  values: List.of(side.values),
  differingColumns: Set.of(side.differingColumns),
);

RowPairData rowPairFromProto(pb.RowPair pair) => RowPairData(
  key: keyValuesFromProto(pair.key),
  source: rowSideFromProto(pair.source),
  target: rowSideFromProto(pair.target),
);

pbenum.SyncDirection syncDirectionToProto(SyncDirection dir) => switch (dir) {
  SyncDirection.sourceToTarget =>
    pbenum.SyncDirection.SYNC_DIRECTION_SOURCE_TO_TARGET,
  SyncDirection.targetToSource =>
    pbenum.SyncDirection.SYNC_DIRECTION_TARGET_TO_SOURCE,
};

pb.SyncSelection syncSelectionToProto(SyncSelectionSpec s) => pb.SyncSelection(
  pair: s.pair,
  kinds: s.kinds.map(diffRowKindToProto),
  keys: s.keys.map(keyValuesToProto),
);
