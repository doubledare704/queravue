import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/features/transfer/application/export_controller.dart';
import 'package:queravue/features/transfer/data/transfer_repository.dart';
import 'package:queravue/features/transfer/domain/transfer_models.dart';

import '../../support/fake_transfer_repository.dart';

const _table = TableExportSource(
  title: 'people',
  sessionId: 's1',
  table: TableRef(schema: 'public', table: 'people'),
);

const _collection = CollectionExportSource(
  title: 'users',
  sessionId: 's1',
  database: 'app',
  collection: 'users',
);

ProviderContainer _container(FakeTransferRepository repository) {
  final container = ProviderContainer(
    overrides: [transferRepositoryProvider.overrideWithValue(repository)],
  );
  addTearDown(container.dispose);
  return container;
}

Future<void> _settle() => Future<void>.delayed(Duration.zero);

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('queravue-export-test-');
    addTearDown(() => dir.delete(recursive: true));
  });

  test(
    'offers the formats the core lists, minus SQL for collections',
    () async {
      final repository = FakeTransferRepository()
        ..fieldPaths = ['_id', 'name', 'address.city'];
      final container = _container(repository);

      final tableProvider = exportControllerProvider(_table);
      container.listen(tableProvider, (_, _) {});
      await _settle();
      expect(container.read(tableProvider).formats, allExportFormats);

      final collectionProvider = exportControllerProvider(_collection);
      container.listen(collectionProvider, (_, _) {});
      await _settle();
      final state = container.read(collectionProvider);
      expect(state.formats, isNot(contains(TransferFormat.sql)));
      expect(state.samplePaths, ['_id', 'name', 'address.city']);
      expect(state.settings.fieldPaths, ['_id', 'name', 'address.city']);
    },
  );

  test('parquet appears only when the core lists it', () async {
    final repository = FakeTransferRepository()
      ..formats = const SupportedFormats(
        exportFormats: [TransferFormat.csv, TransferFormat.parquet],
      );
    final container = _container(repository);
    final provider = exportControllerProvider(_table);
    container.listen(provider, (_, _) {});
    await _settle();
    expect(container.read(provider).formats, [
      TransferFormat.csv,
      TransferFormat.parquet,
    ]);
  });

  test('a collection export to CSV needs field paths', () async {
    final repository = FakeTransferRepository()..fieldPaths = ['_id'];
    final container = _container(repository);
    final provider = exportControllerProvider(_collection);
    container.listen(provider, (_, _) {});
    await _settle();
    final controller = container.read(provider.notifier);

    expect(controller.canStart, isTrue);
    controller.setFieldPaths(const []);
    expect(controller.canStart, isFalse);
    controller.selectFormat(TransferFormat.json);
    expect(controller.canStart, isTrue);
  });

  test(
    'writes the chunks to the destination and reports the summary',
    () async {
      final repository = FakeTransferRepository()
        ..exportEvents = [
          const ExportStarted('people.csv'),
          ExportChunk(Uint8List.fromList('id,name\n'.codeUnits)),
          const ExportProgressed(rows: 1, bytes: 8),
          ExportChunk(Uint8List.fromList('1,Ada\n'.codeUnits)),
          const ExportCompleted(rows: 1, bytes: 14),
        ];
      final container = _container(repository);
      final provider = exportControllerProvider(_table);
      container.listen(provider, (_, _) {});
      await _settle();
      final destination = File('${dir.path}/people.csv');

      await container.read(provider.notifier).start(destination);

      final state = container.read(provider);
      expect(await destination.readAsString(), 'id,name\n1,Ada\n');
      expect(state.succeeded, isTrue);
      expect(state.rows, 1);
      expect(state.bytes, 14);
      expect(state.destinationName, 'people.csv');
      expect(repository.exportCalls.single.settings.format, TransferFormat.csv);
      expect(dir.listSync().map((e) => e.uri.pathSegments.last), [
        'people.csv',
      ]);
    },
  );

  test('a failed export leaves no file and keeps the settings', () async {
    final repository = FakeTransferRepository()
      ..exportEvents = [
        ExportChunk(Uint8List.fromList([1, 2])),
      ]
      ..exportError = const TransferFailure(
        TransferFailureKind.server,
        'relation does not exist',
      );
    final container = _container(repository);
    final provider = exportControllerProvider(_table);
    container.listen(provider, (_, _) {});
    await _settle();
    final destination = File('${dir.path}/people.csv');

    await container.read(provider.notifier).start(destination);

    final state = container.read(provider);
    expect(state.phase, ExportPhase.configuring);
    expect(state.failure?.message, 'relation does not exist');
    expect(destination.existsSync(), isFalse);
    expect(dir.listSync(), isEmpty);
  });

  test('a stream that ends without a summary is a failure', () async {
    final repository = FakeTransferRepository()
      ..exportEvents = [
        ExportChunk(Uint8List.fromList([1])),
      ];
    final container = _container(repository);
    final provider = exportControllerProvider(_table);
    container.listen(provider, (_, _) {});
    await _settle();

    await container
        .read(provider.notifier)
        .start(File('${dir.path}/people.csv'));

    expect(container.read(provider).failure, isNotNull);
    expect(dir.listSync(), isEmpty);
  });

  test('cancel appears after 300 ms and stops the export', () async {
    final repository = FakeTransferRepository()
      ..exportStream = StreamController<ExportEvent>();
    final container = _container(repository);
    final provider = exportControllerProvider(_table);
    container.listen(provider, (_, _) {});
    await _settle();
    final controller = container.read(provider.notifier);
    final destination = File('${dir.path}/people.csv');

    final running = controller.start(destination);
    await _settle();
    expect(container.read(provider).running, isTrue);
    expect(container.read(provider).cancelVisible, isFalse);

    await Future<void>.delayed(const Duration(milliseconds: 350));
    expect(container.read(provider).cancelVisible, isTrue);

    controller.cancel();
    await running;
    final state = container.read(provider);
    expect(state.cancelled, isTrue);
    expect(state.cancelVisible, isFalse);
    expect(state.succeeded, isFalse);
    expect(destination.existsSync(), isFalse);
    expect(dir.listSync(), isEmpty);
  });

  test('the suggested file name follows the source and format', () async {
    final repository = FakeTransferRepository();
    final container = _container(repository);
    const source = TableExportSource(
      title: 'public people/2026',
      sessionId: 's1',
      table: TableRef(table: 'people'),
    );
    final provider = exportControllerProvider(source);
    container.listen(provider, (_, _) {});
    await _settle();
    final controller = container.read(provider.notifier)
      ..selectFormat(TransferFormat.ndjson);

    expect(controller.suggestedFileName, 'public_people_2026.ndjson');
  });
}
