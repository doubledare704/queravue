import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/admin/domain/admin_models.dart';
import 'package:queravue/features/designer/data/design_repository.dart';
import 'package:queravue/features/designer/domain/design_models.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/schema/data/schema_repository.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/features/transfer/application/import_controller.dart';
import 'package:queravue/features/transfer/application/import_state.dart';
import 'package:queravue/features/transfer/application/transfer_capabilities.dart';
import 'package:queravue/features/transfer/data/transfer_repository.dart';
import 'package:queravue/features/transfer/domain/transfer_models.dart';

import '../../support/document_harness.dart' show waitFor;
import '../../support/fake_transfer_repository.dart';

const _people = TableRef(schema: 'public', table: 'people');

class _Schema extends Fake implements SchemaRepository {
  @override
  Future<TableDetails> getTableDetails(
    String sessionId,
    TableRef tableRef, {
    bool refresh = false,
  }) async => TableDetails(
    tableRef: tableRef,
    type: SchemaObjectType.table,
    canEdit: true,
    columns: const [
      ColumnDetails(
        name: 'ID',
        typeName: 'bigint',
        kind: ColumnKind.integer,
        nullable: false,
        isPrimaryKey: true,
      ),
      ColumnDetails(
        name: 'full_name',
        typeName: 'text',
        kind: ColumnKind.text,
        nullable: true,
        isPrimaryKey: false,
      ),
      ColumnDetails(
        name: 'note',
        typeName: 'text',
        kind: ColumnKind.text,
        nullable: true,
        isPrimaryKey: false,
      ),
    ],
  );
}

class _Design extends Fake implements DesignRepository {
  List<SchemaChangeModel>? previewed;
  TableRef? previewedTable;
  AdminResult<DdlPreview> result = const AdminResult.ok(
    DdlPreview(
      statements: [
        DdlStatementModel(
          sql: 'CREATE TABLE fresh (id bigint)',
          destructive: false,
          summary: 'Create table',
        ),
      ],
    ),
  );

  @override
  Future<AdminResult<DdlPreview>> preview(
    String sessionId,
    TableRef ref,
    List<SchemaChangeModel> changes,
  ) async {
    previewedTable = ref;
    previewed = changes;
    return result;
  }
}

const _sqlCaps = TransferCapabilities({'execute', 'bulk_load'});
const _documentCaps = TransferCapabilities({'document_store', 'document_load'});

ImportContext _tableContext({
  bool production = false,
  TransferCapabilities capabilities = _sqlCaps,
  ImportOrigin origin = const TableOrigin(_people),
}) => ImportContext(
  connectionId: 'c1',
  sessionId: 's1',
  origin: origin,
  capabilities: capabilities,
  production: production,
);

class _Harness {
  _Harness(this.context, this.transfer, this.design) {
    container = ProviderContainer(
      overrides: [
        transferRepositoryProvider.overrideWithValue(transfer),
        schemaRepositoryProvider.overrideWithValue(_Schema()),
        designRepositoryProvider.overrideWithValue(design),
      ],
    );
    provider = importControllerProvider(context);
    container.listen(provider, (_, _) {});
  }

  final ImportContext context;
  final FakeTransferRepository transfer;
  final _Design design;
  late final ProviderContainer container;
  late final NotifierProvider<ImportController, ImportState> provider;

  ImportState get state => container.read(provider);
  ImportController get controller => container.read(provider.notifier);
}

Future<void> _settle() => Future<void>.delayed(const Duration(milliseconds: 5));

void main() {
  late Directory dir;
  late File file;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('queravue-import-test-');
    addTearDown(() => dir.delete(recursive: true));
    file = File('${dir.path}/people.csv')
      ..writeAsStringSync('id,name,joined\n1,Ada,2026-01-02\n');
  });

  Future<_Harness> open({
    ImportContext? context,
    FakeTransferRepository? transfer,
  }) async {
    final harness = _Harness(
      context ?? _tableContext(),
      transfer ?? FakeTransferRepository(),
      _Design(),
    );
    addTearDown(harness.container.dispose);
    await _settle();
    return harness;
  }

  test('infers the file and maps columns by name, then by position', () async {
    final h = await open();
    await h.controller.chooseFile(file);

    expect(h.state.inferred?.columns, hasLength(3));
    expect(h.state.format, TransferFormat.csv);
    final columns = h.state.columns;
    expect(columns[0].targetName, 'ID');
    expect(columns[0].include, isTrue);
    expect(columns[1].include, isTrue);
    expect(columns[1].targetName, 'full_name');
    expect(columns[2].targetName, 'note');
    expect(h.transfer.inferredBytes, file.lengthSync());
  });

  test('formats that arrive while the file is read are kept', () async {
    final gate = Completer<void>();
    final transfer = FakeTransferRepository()..formatsGate = gate;
    final h = await open(transfer: transfer);
    final choosing = h.controller.chooseFile(file);
    gate.complete();
    await choosing;
    await _settle();

    expect(h.state.supported.importFormats, contains(TransferFormat.csv));
    expect(h.controller.fileProblem, isNull);
  });

  test(
    'a failed re-inference does not keep the previous file usable',
    () async {
      final h = await open();
      await h.controller.chooseFile(file);
      expect(h.controller.fileProblem, isNull);

      h.transfer.inferError = const TransferFailure(
        TransferFailureKind.network,
        'core went away',
      );
      await h.controller.chooseFile(File('${dir.path}/people.csv'));
      expect(h.controller.fileProblem, 'core went away');
      await h.controller.next();
      expect(h.state.step, ImportStep.file);

      h.transfer.inferError = null;
      await h.controller.updateOptions(
        h.state.options.copyWith(delimiter: ';'),
      );
      expect(h.controller.fileProblem, isNull);
    },
  );

  test('JSON keeps its field names when the header switch is off', () async {
    final transfer = FakeTransferRepository()
      ..inferred = InferredFile(
        format: TransferFormat.json,
        options: const FormatOptions(),
        columns: const [
          InferredColumn(
            name: 'full_name',
            kind: ColumnKind.text,
            suggestedType: 'text',
            nullable: true,
          ),
          InferredColumn(
            name: 'id',
            kind: ColumnKind.integer,
            suggestedType: 'bigint',
            nullable: false,
          ),
        ],
      );
    final h = await open(transfer: transfer);
    await h.controller.chooseFile(file);
    await h.controller.updateOptions(h.state.options.copyWith(header: false));

    expect(h.state.columns.map((c) => c.sourceName), ['full_name', 'id']);
    expect(h.state.columns.map((c) => c.targetName), ['full_name', 'ID']);
  });

  test('a changed column type is not coerced as the inferred kind', () async {
    final transfer = FakeTransferRepository()
      ..importEvents = const [ImportFinished(ImportSummary())];
    final h = await open(
      context: _tableContext(
        origin: const NamespaceOrigin(database: 'app', schema: 'public'),
      ),
      transfer: transfer,
    );
    await h.controller.chooseFile(file);
    h.controller.setNewTableName('fresh');
    h.controller.setTypeName(0, 'text');
    await h.controller.next();
    await h.controller.next();
    await h.controller.run();

    final columns = (transfer.importedPlan!.target as NewTableTarget).columns;
    expect(columns[0].typeName, 'text');
    expect(columns[0].kind, ColumnKind.unknown);
    expect(columns[2].kind, ColumnKind.timestamptz);
  });

  test(
    'Parquet is sent whole for inference, other files in a prefix',
    () async {
      final big = List.filled(inferSampleBytes + 1024, 7);
      final parquet = File('${dir.path}/data.parquet')..writeAsBytesSync(big);
      final text = File('${dir.path}/data.csv')..writeAsBytesSync(big);
      final h = await open();

      await h.controller.chooseFile(parquet);
      expect(h.transfer.inferredBytes, big.length);
      await h.controller.chooseFile(text);
      expect(h.transfer.inferredBytes, inferSampleBytes);
    },
  );

  test('a new table cannot be made from a file without columns', () async {
    final transfer = FakeTransferRepository()
      ..inferred = const InferredFile(
        format: TransferFormat.parquet,
        options: FormatOptions(),
        warnings: ['schema footer not in the sample'],
      )
      ..formats = const SupportedFormats(
        importFormats: [TransferFormat.parquet],
      );
    final h = await open(
      context: _tableContext(
        origin: const NamespaceOrigin(database: 'app', schema: 'public'),
      ),
      transfer: transfer,
    );
    await h.controller.chooseFile(file);
    h.controller.setNewTableName('fresh');

    expect(
      h.controller.targetProblem,
      'The file has no readable columns to create a table from.',
    );
  });

  test('two columns cannot share a target', () async {
    final h = await open();
    await h.controller.chooseFile(file);
    h.controller.setTargetName(1, 'ID');
    expect(
      h.controller.targetProblem,
      'Two columns have the same target name.',
    );
    h.controller.setInclude(1, false);
    expect(h.controller.targetProblem, isNull);
  });

  test('a rejected file keeps the wizard on the first step', () async {
    final transfer = FakeTransferRepository()
      ..inferred = const InferredFile(
        format: TransferFormat.csv,
        options: FormatOptions(),
        failure: TransferFailure(TransferFailureKind.parse, 'not a table'),
      );
    final h = await open(transfer: transfer);
    await h.controller.chooseFile(file);

    expect(h.controller.fileProblem, 'not a table');
    await h.controller.next();
    expect(h.state.step, ImportStep.file);
  });

  test('changing the delimiter re-infers with the chosen options', () async {
    final h = await open();
    await h.controller.chooseFile(file);
    await h.controller.updateOptions(
      h.state.options.copyWith(delimiter: ';', header: false),
    );

    final call = h.transfer.inferCalls.last;
    expect(call.format, TransferFormat.csv);
    expect(call.options?.delimiter, ';');
    expect(h.state.options.header, isFalse);
    expect(h.state.columns.map((c) => c.sourceName), [
      'column_1',
      'column_2',
      'column_3',
    ]);
  });

  test('an existing-table import sends the mapping, policy and rows', () async {
    final transfer = FakeTransferRepository()
      ..importEvents = const [
        ImportProgressed(rowsCommitted: 1, bytesRead: 10),
        ImportFinished(ImportSummary(rowsCommitted: 1)),
      ];
    final h = await open(transfer: transfer);
    await h.controller.chooseFile(file);
    h.controller.setInclude(2, false);
    h.controller.setErrorPolicy(ImportErrorPolicy.skip);
    h.controller.setMaxRowErrors(5);
    await h.controller.next();
    await h.controller.next();
    expect(h.state.step, ImportStep.review);

    await h.controller.run();

    final plan = transfer.importedPlan!;
    expect(plan.target, isA<ExistingTableTarget>());
    expect(plan.mappings.map((m) => (m.sourceIndex, m.targetColumn)), [
      (0, 'ID'),
      (1, 'full_name'),
    ]);
    expect(plan.errorPolicy, ImportErrorPolicy.skip);
    expect(plan.maxRowErrors, 5);
    expect(plan.confirmed, isFalse);
    expect(transfer.importedBytes, file.lengthSync());
    expect(h.state.step, ImportStep.report);
    expect(h.state.summary?.rowsCommitted, 1);
    expect(h.state.runFailure, isNull);
  });

  test('a file is sent in chunks of at most 1 MiB', () async {
    final big = File('${dir.path}/big.csv')
      ..writeAsBytesSync(List.filled((2 << 20) + 17, 0x61));
    final transfer = FakeTransferRepository()
      ..importEvents = const [ImportFinished(ImportSummary())];
    final h = await open(transfer: transfer);
    await h.controller.chooseFile(big);
    await h.controller.next();
    await h.controller.next();
    await h.controller.run();

    expect(transfer.importedBytes, (2 << 20) + 17);
    expect(transfer.importedChunks, 3);
    expect(transfer.largestChunk, transferChunkBytes);
    expect(transfer.inferredBytes, (2 << 20) + 17);
  });

  test('a production connection needs the confirmation', () async {
    final transfer = FakeTransferRepository()
      ..importEvents = const [ImportFinished(ImportSummary())];
    final h = await open(
      context: _tableContext(production: true),
      transfer: transfer,
    );
    await h.controller.chooseFile(file);
    await h.controller.next();
    await h.controller.next();

    expect(h.controller.canRun, isFalse);
    await h.controller.run();
    expect(transfer.importedPlan, isNull);

    h.controller.setConfirmedProduction(true);
    expect(h.controller.canRun, isTrue);
    await h.controller.run();
    expect(transfer.importedPlan?.confirmed, isTrue);
  });

  test('a new table previews its DDL before the import runs', () async {
    final transfer = FakeTransferRepository()
      ..importEvents = const [
        ImportFinished(ImportSummary(rowsCommitted: 2, ddl: 'CREATE TABLE')),
      ];
    final h = await open(
      context: _tableContext(
        origin: const NamespaceOrigin(database: 'app', schema: 'public'),
      ),
      transfer: transfer,
    );
    await h.controller.chooseFile(file);
    expect(h.state.targetKind, ImportTargetKind.newTable);
    expect(h.controller.targetProblem, 'Name the new table.');
    h.controller.setNewTableName('fresh');
    h.controller.setTypeName(1, 'varchar(40)');
    await h.controller.next();
    await h.controller.next();

    expect(h.state.ddlPreview?.statements.single.sql, contains('CREATE TABLE'));
    final design = h.design;
    expect(design.previewedTable?.table, 'fresh');
    expect(design.previewedTable?.schema, 'public');
    final change = design.previewed!.single as CreateTableChange;
    expect(change.columns.map((c) => c.typeName), [
      'bigint',
      'varchar(40)',
      'timestamptz',
    ]);

    await h.controller.run();
    final plan = transfer.importedPlan!;
    final target = plan.target as NewTableTarget;
    expect(target.table.table, 'fresh');
    expect(target.columns.map((c) => c.name), ['id', 'name', 'joined']);
    expect(target.columns.first.kind, ColumnKind.integer);
    expect(h.state.summary?.ddl, 'CREATE TABLE');
  });

  test('a collection import maps text fields and needs a name', () async {
    final transfer = FakeTransferRepository()
      ..importEvents = const [ImportFinished(ImportSummary(rowsCommitted: 1))];
    final h = await open(
      context: _tableContext(
        capabilities: _documentCaps,
        origin: const CollectionOrigin(database: 'app', collection: 'users'),
      ),
      transfer: transfer,
    );
    await h.controller.chooseFile(file);
    expect(h.state.targetKind, ImportTargetKind.collection);
    expect(h.state.collectionName, 'users');
    h.controller.setTargetName(1, 'display');
    await h.controller.next();
    await h.controller.next();
    await h.controller.run();

    final plan = transfer.importedPlan!;
    expect((plan.target as CollectionTarget).database, 'app');
    expect(plan.mappings.map((m) => m.targetColumn), [
      'id',
      'display',
      'joined',
    ]);
  });

  test('an SQL script skips the target and mapping', () async {
    final transfer = FakeTransferRepository()
      ..inferred = const InferredFile(
        format: TransferFormat.sql,
        options: FormatOptions(),
      )
      ..importEvents = const [ImportFinished(ImportSummary(rowsCommitted: 3))];
    final h = await open(transfer: transfer);
    await h.controller.chooseFile(file);
    await h.controller.next();

    expect(h.state.step, ImportStep.review);
    await h.controller.run();
    expect(transfer.importedPlan?.target, isNull);
    expect(transfer.importedPlan?.mappings, isEmpty);
  });

  test('a row error stops the import and keeps the committed count', () async {
    final transfer = FakeTransferRepository()
      ..importEvents = const [
        ImportProgressed(rowsCommitted: 500, bytesRead: 4096),
        ImportFailed(
          TransferFailure(TransferFailureKind.constraint, 'duplicate key'),
        ),
        ImportFinished(
          ImportSummary(
            rowsCommitted: 500,
            rowsSkipped: 1,
            rowErrors: [
              ImportRowError(line: 501, column: 'ID', message: 'duplicate key'),
            ],
          ),
        ),
      ];
    final h = await open(transfer: transfer);
    await h.controller.chooseFile(file);
    await h.controller.next();
    await h.controller.next();
    await h.controller.run();

    expect(h.state.runFailure?.kind, TransferFailureKind.constraint);
    expect(h.state.committed, 500);
    expect(h.state.summary?.rowErrors.single.line, 501);
    expect(h.state.step, ImportStep.report);
  });

  test('cancel shows after 300 ms and keeps the last progress count', () async {
    final hold = Completer<void>();
    final transfer = FakeTransferRepository()
      ..importEvents = const [
        ImportProgressed(rowsCommitted: 1000, bytesRead: 8192),
      ]
      ..importHold = hold;
    final h = await open(transfer: transfer);
    await h.controller.chooseFile(file);
    await h.controller.next();
    await h.controller.next();

    final running = h.controller.run();
    expect(h.state.running, isTrue);
    expect(h.state.cancelVisible, isFalse);

    await Future<void>.delayed(const Duration(milliseconds: 350));
    await waitFor(() => h.state.rowsCommitted == 1000);
    expect(h.state.cancelVisible, isTrue);

    h.controller.cancel();
    await running;
    expect(h.state.cancelled, isTrue);
    expect(h.state.committed, 1000);
    expect(h.state.summary, isNull);
    expect(h.state.step, ImportStep.report);
    expect(h.state.cancelVisible, isFalse);
  });

  test('a transport failure is reported with the committed count', () async {
    final transfer = FakeTransferRepository()
      ..importEvents = const [
        ImportProgressed(rowsCommitted: 20, bytesRead: 100),
      ]
      ..importError = const TransferFailure(
        TransferFailureKind.network,
        'core went away',
      );
    final h = await open(transfer: transfer);
    await h.controller.chooseFile(file);
    await h.controller.next();
    await h.controller.next();
    await h.controller.run();

    expect(h.state.runFailure?.message, 'core went away');
    expect(h.state.committed, 20);
  });

  test('connections without bulk loading offer no table target', () async {
    final h = await open(
      context: _tableContext(
        capabilities: const TransferCapabilities({'execute'}),
      ),
    );
    expect(h.controller.targetKinds, isEmpty);
    await h.controller.chooseFile(file);
    expect(h.controller.fileProblem, 'This connection cannot load data.');
  });

  test('SQL import is offered only with the execute capability', () async {
    final transfer = FakeTransferRepository();
    final withSql = await open(transfer: transfer);
    expect(withSql.state.supported.importFormats, contains(TransferFormat.sql));

    final withoutSql = await open(
      context: _tableContext(
        capabilities: _documentCaps,
        origin: const CollectionOrigin(database: 'app', collection: 'c'),
      ),
      transfer: FakeTransferRepository(),
    );
    expect(
      withoutSql.state.supported.importFormats,
      isNot(contains(TransferFormat.sql)),
    );
  });
}
