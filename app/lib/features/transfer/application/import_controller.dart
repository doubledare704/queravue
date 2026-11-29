import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/domain/cancellation.dart';
import '../../designer/data/design_repository.dart';
import '../../designer/domain/design_models.dart';
import '../../documents/application/document_tab_controller.dart'
    show kCancelDelay;
import '../../schema/data/schema_repository.dart';
import '../../schema/domain/schema_models.dart';
import '../data/transfer_files.dart';
import '../data/transfer_repository.dart';
import '../domain/transfer_models.dart';
import 'import_state.dart';

final importControllerProvider = NotifierProvider.autoDispose
    .family<ImportController, ImportState, ImportContext>(ImportController.new);

class ImportController extends Notifier<ImportState> {
  ImportController(this.context);

  final ImportContext context;
  late TransferRepository _repository;
  File? _file;
  CancellationToken? _inferring;
  CancellationToken? _operation;
  Timer? _cancelReveal;
  int _ddlRequest = 0;

  @override
  ImportState build() {
    _repository = ref.watch(transferRepositoryProvider);
    ref.onDispose(() {
      _inferring?.cancel();
      _operation?.cancel();
      _cancelReveal?.cancel();
    });
    scheduleMicrotask(() {
      if (ref.mounted) unawaited(_load());
    });
    return _initialState();
  }

  ImportState _initialState() => switch (context.origin) {
    TableOrigin(:final table) => ImportState(
      targetKind: context.capabilities.loadsTables
          ? ImportTargetKind.existingTable
          : ImportTargetKind.newTable,
      targetTable: table,
    ),
    CollectionOrigin(:final collection) => ImportState(
      targetKind: ImportTargetKind.collection,
      collectionName: collection,
    ),
    NamespaceOrigin(:final documents) => ImportState(
      targetKind: documents
          ? ImportTargetKind.collection
          : ImportTargetKind.newTable,
    ),
  };

  List<ImportTargetKind> get targetKinds => switch (context.origin) {
    TableOrigin() => [
      if (context.capabilities.loadsTables) ImportTargetKind.existingTable,
      if (context.capabilities.canCreateTables) ImportTargetKind.newTable,
    ],
    CollectionOrigin() => [
      if (context.capabilities.loadsDocuments) ImportTargetKind.collection,
    ],
    NamespaceOrigin(:final documents) =>
      documents
          ? [
              if (context.capabilities.loadsDocuments)
                ImportTargetKind.collection,
            ]
          : [
              if (context.capabilities.canCreateTables)
                ImportTargetKind.newTable,
            ],
  };

  Future<void> _load() async {
    try {
      final supported = await _repository.listFormats();
      if (!ref.mounted) return;
      state = state.copyWith(
        supported: SupportedFormats(
          importFormats: [
            for (final format in supported.importFormats)
              if (format != TransferFormat.sql || context.capabilities.runsSql)
                format,
          ],
          exportFormats: supported.exportFormats,
        ),
      );
    } on TransferFailure catch (failure) {
      if (ref.mounted) state = state.copyWith(failure: failure);
    }
    final table = state.targetTable;
    if (table != null && context.capabilities.loadsTables) {
      try {
        final details = await ref
            .read(schemaRepositoryProvider)
            .getTableDetails(context.sessionId, table);
        if (!ref.mounted) return;
        state = state.copyWith(targetColumns: details.columns);
        _replan();
      } on Object catch (error) {
        if (ref.mounted) {
          state = state.copyWith(
            failure: TransferFailure(
              TransferFailureKind.server,
              error.toString(),
            ),
          );
        }
      }
    }
  }

  Future<void> chooseFile(File file) async {
    if (state.running) return;
    final bytes = await file.length();
    _file = file;
    state = state.copyWith(
      fileName: file.uri.pathSegments.last,
      fileBytes: bytes,
      step: ImportStep.file,
    );
    await _infer();
  }

  Future<void> selectFormat(TransferFormat format) =>
      _infer(format: format, options: const FormatOptions());

  Future<void> updateOptions(FormatOptions options) =>
      _infer(format: state.format, options: options, keepHeader: true);

  Future<void> _infer({
    TransferFormat? format,
    FormatOptions? options,
    bool keepHeader = false,
  }) async {
    final file = _file;
    if (file == null) return;
    _inferring?.cancel();
    final cancel = _inferring = CancellationToken();
    state = state.copyWith(inferring: true, clearFailure: true);
    try {
      final inferred = await _repository.infer(
        sessionId: context.sessionId,
        filename: state.fileName,
        bytes: readTransferFile(
          file,
          cancel,
          limit: _readsWholeFile(format)
              ? parquetInferMaxBytes
              : inferSampleBytes,
        ),
        format: format,
        options: options,
      );
      if (!ref.mounted || !identical(_inferring, cancel)) return;
      final detected = keepHeader && options != null
          ? inferred.options.copyWith(header: options.header)
          : inferred.options;
      state = state.copyWith(
        inferring: false,
        inferred: inferred,
        format: inferred.format,
        options: detected,
      );
      _replan();
    } on OperationCancelled {
      return;
    } on TransferFailure catch (failure) {
      if (ref.mounted && identical(_inferring, cancel)) {
        state = state.copyWith(inferring: false, failure: failure);
      }
    } on FileSystemException catch (error) {
      if (ref.mounted && identical(_inferring, cancel)) {
        state = state.copyWith(
          inferring: false,
          failure: TransferFailure(TransferFailureKind.server, error.message),
        );
      }
    }
  }

  bool _readsWholeFile(TransferFormat? assumed) =>
      (assumed ?? state.format) == TransferFormat.parquet ||
      state.fileName.toLowerCase().endsWith('.parquet');

  void selectTargetKind(ImportTargetKind kind) {
    if (state.running || !targetKinds.contains(kind)) return;
    state = state.copyWith(targetKind: kind, clearDdl: true);
    _replan();
  }

  void setNewTableName(String name) =>
      state = state.copyWith(newTableName: name.trim(), clearDdl: true);

  void setCollectionName(String name) =>
      state = state.copyWith(collectionName: name.trim());

  void _replan() {
    final inferred = state.inferred;
    if (inferred == null || !inferred.hasColumns) {
      state = state.copyWith(columns: const []);
      return;
    }
    final namedByHeader = !state.format.isDelimited || state.options.header;
    final names = [
      for (final (i, column) in inferred.columns.indexed)
        namedByHeader ? column.name : 'column_${i + 1}',
    ];
    final targets = state.targetColumns;
    final used = <int>{};
    int? match(int sourceIndex) {
      final byName = targets.indexWhere(
        (t) => t.name.toLowerCase() == names[sourceIndex].toLowerCase(),
      );
      if (byName >= 0 && !used.contains(byName)) return byName;
      final positional = sourceIndex;
      return positional < targets.length &&
              !used.contains(positional) &&
              !names.any(
                (n) =>
                    n.toLowerCase() == targets[positional].name.toLowerCase(),
              )
          ? positional
          : null;
    }

    state = state.copyWith(
      columns: [
        for (final (i, column) in inferred.columns.indexed)
          switch (state.targetKind) {
            ImportTargetKind.existingTable => () {
              final index = match(i);
              if (index != null) used.add(index);
              return ImportColumnPlan(
                sourceIndex: i,
                sourceName: names[i],
                kind: column.kind,
                include: index != null,
                targetName: index == null ? '' : targets[index].name,
              );
            }(),
            ImportTargetKind.newTable => ImportColumnPlan(
              sourceIndex: i,
              sourceName: names[i],
              kind: column.kind,
              targetName: names[i],
              typeName: column.suggestedType,
              suggestedType: column.suggestedType,
              nullable: column.nullable,
            ),
            ImportTargetKind.collection => ImportColumnPlan(
              sourceIndex: i,
              sourceName: names[i],
              kind: column.kind,
              targetName: names[i],
            ),
          },
      ],
    );
  }

  void _updateColumn(
    int sourceIndex,
    ImportColumnPlan Function(ImportColumnPlan) change,
  ) {
    state = state.copyWith(
      columns: [
        for (final column in state.columns)
          column.sourceIndex == sourceIndex ? change(column) : column,
      ],
      clearDdl: true,
    );
  }

  void setInclude(int sourceIndex, bool include) =>
      _updateColumn(sourceIndex, (c) => c.copyWith(include: include));

  void setTargetName(int sourceIndex, String name) => _updateColumn(
    sourceIndex,
    (c) => c.copyWith(targetName: name, include: name.isNotEmpty),
  );

  void setTypeName(int sourceIndex, String typeName) =>
      _updateColumn(sourceIndex, (c) => c.copyWith(typeName: typeName));

  void setNullable(int sourceIndex, bool nullable) =>
      _updateColumn(sourceIndex, (c) => c.copyWith(nullable: nullable));

  void setErrorPolicy(ImportErrorPolicy policy) =>
      state = state.copyWith(errorPolicy: policy);

  void setMaxRowErrors(int count) =>
      state = state.copyWith(maxRowErrors: count.clamp(1, 100000));

  void setConfirmedProduction(bool confirmed) =>
      state = state.copyWith(confirmedProduction: confirmed);

  String? get fileProblem {
    final inferred = state.inferred;
    if (!state.hasFile) return 'Choose a file to import.';
    if (state.inferring) return 'Reading the file…';
    if (state.failure != null) return state.failure!.message;
    if (inferred == null) return 'Reading failed.';
    if (inferred.failure != null) return inferred.failure!.message;
    if (!state.supported.importFormats.contains(state.format)) {
      return '${state.format.label} import is not available.';
    }
    if (targetKinds.isEmpty && !state.isScript) {
      return 'This connection cannot load data.';
    }
    return null;
  }

  String? get targetProblem {
    if (state.isScript) return null;
    final included = state.columns.where((c) => c.include).toList();
    final hasColumns = state.hasColumns;
    switch (state.targetKind) {
      case ImportTargetKind.existingTable:
        if (state.targetTable == null) return 'No target table.';
        if (state.targetColumns.isEmpty) return 'Reading the table…';
      case ImportTargetKind.newTable:
        if (!state.hasColumns) {
          return 'The file has no readable columns to create a table from.';
        }
        if (state.newTableName.isEmpty) return 'Name the new table.';
        if (included.any((c) => c.typeName.trim().isEmpty)) {
          return 'Every column needs a type.';
        }
      case ImportTargetKind.collection:
        if (state.collectionName.isEmpty) return 'Name the collection.';
    }
    if (hasColumns) {
      if (included.isEmpty) return 'Map at least one column.';
      if (included.any((c) => c.targetName.trim().isEmpty)) {
        return 'Every mapped column needs a name.';
      }
      final names = included.map((c) => c.targetName.toLowerCase());
      if (names.toSet().length != included.length) {
        return 'Two columns have the same target name.';
      }
    }
    return null;
  }

  bool get canRun =>
      !state.running &&
      fileProblem == null &&
      targetProblem == null &&
      (!context.production || state.confirmedProduction);

  Future<void> next() async {
    switch (state.step) {
      case ImportStep.file:
        if (fileProblem != null) return;
        if (state.isScript) {
          state = state.copyWith(step: ImportStep.review);
        } else {
          state = state.copyWith(step: ImportStep.target);
        }
      case ImportStep.target:
        if (targetProblem != null) return;
        state = state.copyWith(step: ImportStep.review);
        if (state.targetKind == ImportTargetKind.newTable) {
          await _previewDdl();
        }
      case ImportStep.review:
      case ImportStep.running:
      case ImportStep.report:
        break;
    }
  }

  void back() {
    switch (state.step) {
      case ImportStep.target:
        state = state.copyWith(step: ImportStep.file);
      case ImportStep.review:
        state = state.copyWith(
          step: state.isScript ? ImportStep.file : ImportStep.target,
        );
      case ImportStep.file:
      case ImportStep.running:
      case ImportStep.report:
        break;
    }
  }

  TableRef get _newTableRef => switch (context.origin) {
    TableOrigin(:final table) => TableRef(
      database: table.database,
      schema: table.schema,
      table: state.newTableName,
    ),
    NamespaceOrigin(:final database, :final schema) => TableRef(
      database: database,
      schema: schema,
      table: state.newTableName,
    ),
    CollectionOrigin(:final database) => TableRef(
      database: database,
      table: state.newTableName,
    ),
  };

  String get _collectionDatabase => switch (context.origin) {
    CollectionOrigin(:final database) => database,
    NamespaceOrigin(:final database) => database,
    TableOrigin(:final table) => table.database,
  };

  List<NewTableColumn> get _newColumns => [
    for (final column in state.columns)
      if (column.include)
        NewTableColumn(
          name: column.targetName.trim(),
          typeName: column.typeName.trim(),
          kind: column.destinationKind,
          nullable: column.nullable,
        ),
  ];

  Future<void> _previewDdl() async {
    final request = ++_ddlRequest;
    state = state.copyWith(ddlLoading: true, clearDdl: true);
    try {
      final result = await ref.read(designRepositoryProvider).preview(
        context.sessionId,
        _newTableRef,
        [
          CreateTableChange([
            for (final column in _newColumns)
              ColumnDraft(
                name: column.name,
                typeName: column.typeName,
                nullable: column.nullable,
              ),
          ]),
        ],
      );
      if (!ref.mounted || request != _ddlRequest) return;
      state = result.isOk
          ? state.copyWith(ddlLoading: false, ddlPreview: result.value)
          : state.copyWith(ddlLoading: false, ddlError: result.error!.message);
    } on Object catch (error) {
      if (ref.mounted && request == _ddlRequest) {
        state = state.copyWith(ddlLoading: false, ddlError: error.toString());
      }
    }
  }

  ImportPlan buildPlan() {
    final included = [
      for (final column in state.columns)
        if (column.include) column,
    ];
    final mappings = [
      for (final column in included)
        ColumnMapping(column.sourceIndex, column.targetColumn),
    ];
    final ImportTarget? target = state.isScript
        ? null
        : switch (state.targetKind) {
            ImportTargetKind.existingTable => ExistingTableTarget(
              state.targetTable!,
            ),
            ImportTargetKind.newTable => NewTableTarget(
              _newTableRef,
              _newColumns,
            ),
            ImportTargetKind.collection => CollectionTarget(
              database: _collectionDatabase,
              collection: state.collectionName,
            ),
          };
    return ImportPlan(
      sessionId: context.sessionId,
      format: state.format,
      options: state.options,
      target: target,
      mappings: state.isScript ? const [] : mappings,
      errorPolicy: state.errorPolicy,
      maxRowErrors: state.errorPolicy == ImportErrorPolicy.skip
          ? state.maxRowErrors
          : 0,
      confirmed: context.production && state.confirmedProduction,
    );
  }

  Future<void> run() async {
    final file = _file;
    if (file == null || !canRun) return;
    final cancel = _operation = CancellationToken();
    state = state.copyWith(
      step: ImportStep.running,
      clearRun: true,
      cancelVisible: false,
    );
    _cancelReveal?.cancel();
    _cancelReveal = Timer(kCancelDelay, () {
      if (ref.mounted && identical(_operation, cancel) && state.running) {
        state = state.copyWith(cancelVisible: true);
      }
    });
    try {
      await for (final event in _repository.import(
        buildPlan(),
        readTransferFile(file, cancel),
        cancel,
      )) {
        if (!ref.mounted || !identical(_operation, cancel)) return;
        switch (event) {
          case ImportProgressed():
            state = state.copyWith(
              rowsCommitted: event.rowsCommitted,
              bytesRead: event.bytesRead,
            );
          case ImportFailed(:final failure):
            state = state.copyWith(
              runFailure: failure,
              cancelled: failure.kind == TransferFailureKind.canceled,
            );
          case ImportFinished(:final summary):
            state = state.copyWith(summary: summary);
        }
      }
    } on OperationCancelled {
      if (ref.mounted && identical(_operation, cancel)) {
        state = state.copyWith(cancelled: true);
      }
    } on TransferFailure catch (failure) {
      if (ref.mounted && identical(_operation, cancel)) {
        state = state.copyWith(
          runFailure: failure,
          cancelled: failure.kind == TransferFailureKind.canceled,
        );
      }
    } on FileSystemException catch (error) {
      if (ref.mounted && identical(_operation, cancel)) {
        state = state.copyWith(
          runFailure: TransferFailure(
            TransferFailureKind.server,
            error.message,
          ),
        );
      }
    }
    if (!ref.mounted || !identical(_operation, cancel)) return;
    _cancelReveal?.cancel();
    _operation = null;
    state = state.copyWith(step: ImportStep.report, cancelVisible: false);
  }

  void cancel() => _operation?.cancel();

  void restart() {
    if (state.running) return;
    state = state.copyWith(step: ImportStep.review, clearRun: true);
  }
}

extension on ImportColumnPlan {
  String get targetColumn => targetName.trim();
}
