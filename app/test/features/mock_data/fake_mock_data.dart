import 'dart:async';

import 'package:fixnum/fixnum.dart';
import 'package:queravue/core_client/gen/queravue/v1/mockdata.pb.dart' as pb;
import 'package:queravue/core_client/gen/queravue/v1/schema.pb.dart'
    as schema_pb;
import 'package:queravue/core_client/gen/queravue/v1/transfer.pb.dart'
    as transfer_pb;
import 'package:queravue/features/mock_data/data/mock_data_repository.dart';
import 'package:queravue/features/mock_data/domain/mock_models.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';

const fakerKinds = ['name', 'email', 'city', 'word', 'uuid'];

schema_pb.TableRef tableRef(String name) =>
    schema_pb.TableRef(schema: 'public', table: name);

pb.MockColumnRule fakerRule(String column, String kind) => pb.MockColumnRule(
  columnOrPath: column,
  faker: pb.FakerRule(kind: kind),
);

pb.MockColumnRule sequenceRule(String column) => pb.MockColumnRule(
  columnOrPath: column,
  sequence: pb.SequenceRule(start: Int64(1), step: Int64(1)),
);

pb.MockColumnRule foreignKeyRule(String column, String parent) =>
    pb.MockColumnRule(
      columnOrPath: column,
      foreignKey: pb.ForeignKeyRule(
        parent: tableRef(parent),
        parentColumn: 'id',
      ),
    );

pb.MockTarget tableTarget_(
  String name,
  List<pb.MockColumnRule> rules, {
  int rows = 1000,
}) => pb.MockTarget(
  target: pb.MockTargetRef(table: tableRef(name)),
  rows: Int64(rows),
  rules: rules,
);

pb.MockTarget collectionTarget_(
  String name,
  List<pb.MockColumnRule> rules, {
  int rows = 1000,
}) => pb.MockTarget(
  target: pb.MockTargetRef(
    collection: transfer_pb.CollectionRef(database: 'shop', collection: name),
  ),
  rows: Int64(rows),
  rules: rules,
);

TableRef tableOf(String name) => TableRef(schema: 'public', table: name);

pb.MockSpec customersAndOrders({int seed = 5}) => pb.MockSpec(
  seed: Int64(seed),
  targets: [
    tableTarget_('customers', [
      sequenceRule('id'),
      fakerRule('name', 'name'),
      fakerRule('email', 'email'),
    ]),
    tableTarget_('orders', [
      sequenceRule('id'),
      foreignKeyRule('customer_id', 'customers'),
    ], rows: 5000),
  ],
);

pb.MockCycleEdge cycleEdge(
  String child,
  String parent,
  String constraint, {
  bool nullable = false,
}) => pb.MockCycleEdge(
  child: tableRef(child),
  parent: tableRef(parent),
  constraintName: constraint,
  nullable: nullable,
);

MockPreviewTable previewOf(String table, List<String> columns, int rows) =>
    MockPreviewTable(
      target: pb.MockTargetRef(table: tableRef(table)),
      columns: columns,
      rows: [
        for (var i = 0; i < rows; i++) [for (final _ in columns) 'v$i'],
      ],
      documents: const [],
    );

class FakeMockDataRepository implements MockDataRepository {
  MockSuggestion Function(List<TableRef> tables, List<TableRef> collections)?
  onSuggest;
  MockFailure? suggestFailure;
  MockFailure? previewFailure;
  final suggested = <List<TableRef>>[];
  final previewed = <pb.MockSpec>[];
  final runs = <({pb.MockSpec spec, bool confirmed})>[];
  final runControllers = <StreamController<MockRunEvent>>[];
  bool requireConfirmation = false;
  Future<void>? previewGate;
  final calls = <String>[];

  MockSuggestion suggestion = MockSuggestion(
    spec: customersAndOrders(),
    cycles: const [],
    fakerKinds: fakerKinds,
    warnings: const [],
  );

  StreamController<MockRunEvent> get lastRun => runControllers.last;

  @override
  Future<MockSuggestion> suggest({
    required String sessionId,
    List<TableRef> tables = const [],
    List<TableRef> collections = const [],
    int rows = 0,
  }) async {
    calls.add('suggest');
    suggested.add([...tables, ...collections]);
    final failure = suggestFailure;
    if (failure != null) throw failure;
    return onSuggest?.call(tables, collections) ?? suggestion;
  }

  @override
  Future<List<MockPreviewTable>> preview({
    required String sessionId,
    required pb.MockSpec spec,
    int rows = 0,
  }) async {
    calls.add('preview-start');
    previewed.add(spec.deepCopy());
    await previewGate;
    calls.add('preview-end');
    final failure = previewFailure;
    if (failure != null) throw failure;
    return [
      for (final t in spec.targets)
        MockPreviewTable(
          target: t.target,
          columns: [for (final r in t.rules) r.columnOrPath],
          rows: [
            for (var i = 0; i < 3; i++)
              [for (final _ in t.rules) 'seed${spec.seed}-$i'],
          ],
          documents: const [],
        ),
    ];
  }

  @override
  Stream<MockRunEvent> run({
    required String sessionId,
    required pb.MockSpec spec,
    required bool confirmed,
  }) {
    calls.add('run');
    runs.add((spec: spec.deepCopy(), confirmed: confirmed));
    final controller = StreamController<MockRunEvent>();
    runControllers.add(controller);
    if (requireConfirmation && !confirmed) {
      scheduleMicrotask(() {
        controller
          ..add(
            const MockErrorEvent(
              MockFailure(
                MockErrorKind.MOCK_ERROR_KIND_CONFIRMATION_REQUIRED,
                'confirmation required',
              ),
            ),
          )
          ..add(const MockSummaryEvent(0, 0, []))
          ..close();
      });
    }
    return controller.stream;
  }
}
