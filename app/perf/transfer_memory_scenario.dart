import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/data/query_repository.dart';
import 'package:queravue/features/editor/domain/query_models.dart';
import 'package:queravue/features/schema/domain/schema_models.dart';
import 'package:queravue/features/transfer/application/export_controller.dart';
import 'package:queravue/features/transfer/application/import_controller.dart';
import 'package:queravue/features/transfer/application/import_state.dart';
import 'package:queravue/features/transfer/application/transfer_capabilities.dart';
import 'package:queravue/features/transfer/domain/transfer_models.dart';

import 'rss_report.dart';

const _settle = Duration(seconds: 10);
const _exportTable = 'qv_perf_export';
const _importTable = 'qv_perf_import';
const _exportRows = 1000000;
const _importFileBytes = 1 << 30;

String _env(String key, String fallback) =>
    Platform.environment[key] ?? fallback;

class TransferMemoryScenario {
  TransferMemoryScenario(this.container, this.report);

  final ProviderContainer container;
  final RssReport report;

  late final String _sessionId;
  late final TransferCapabilities _capabilities;
  late final String _connectionId;

  Future<void> run() async {
    await _until(
      'core connection',
      () => container.read(coreStatusProvider) is CoreConnected,
    );
    await report.checkpointsHeader();
    await report.idleUntil(const Duration(seconds: 30));
    await report.checkpoint('idle 30 s after launch');

    final scratch = await Directory.systemTemp.createTemp('queravue-xfer-');
    final profile = await _createProfile();
    try {
      await _connect(profile);
      await report.checkpoint('PostgreSQL connection open', after: _settle);

      await _sql('DROP TABLE IF EXISTS public.$_exportTable');
      await _sql('DROP TABLE IF EXISTS public.$_importTable');
      await _sql(_createExportTable);
      final bigCsv = await _generateCsv(scratch);
      await report.checkpoint('fixtures ready', after: _settle);

      await _export(scratch, TransferFormat.csv);
      await report.checkpoint('after CSV export', after: _settle);

      await _export(scratch, TransferFormat.ndjson);
      await report.checkpoint('after NDJSON export', after: _settle);

      await _import(bigCsv);
      await report.checkpoint('after 1 GiB import', after: _settle);

      await _sql('DROP TABLE IF EXISTS public.$_exportTable');
      await _sql('DROP TABLE IF EXISTS public.$_importTable');
      await _disconnect(profile);
      await report.checkpoint(
        'disconnected',
        after: const Duration(seconds: 20),
      );
    } finally {
      await container.read(connectionsRepositoryProvider).delete(profile.id);
      await scratch.delete(recursive: true);
    }
    await report.finish();
  }

  static const _createExportTable =
      'CREATE TABLE public.$_exportTable AS '
      "SELECT g AS id, 'customer ' || g AS name, "
      '(g % 100000)::numeric(14,2) AS amount, '
      "now() - (g || ' seconds')::interval AS created, "
      '(g % 2 = 0) AS active, '
      "'a payload of about forty characters' AS payload "
      'FROM generate_series(1, $_exportRows) AS g';

  Future<ConnectionProfile> _createProfile() async {
    final profile = await container
        .read(connectionsRepositoryProvider)
        .create(
          ConnectionProfile(
            name: 'Release transfer perf',
            engineId: 'postgres',
            params: {
              'host': _env('PG_HOST', '127.0.0.1'),
              'port': _env('PG_PORT', '5432'),
              'database': _env('PG_DB', 'queravue'),
              'user': _env('PG_USER', 'queravue'),
              'sslmode': 'disable',
            },
          ),
          password: _env('PG_PASSWORD', 'queravue'),
        );
    await container.read(connectionsControllerProvider.notifier).reload();
    container.read(selectedConnectionProvider.notifier).select(profile.id);
    _connectionId = profile.id;
    return profile;
  }

  Future<void> _connect(ConnectionProfile profile) async {
    final session = await container
        .read(connectionSessionProvider(profile.id).notifier)
        .connect();
    if (session == null) throw StateError('could not connect to PostgreSQL');
    _sessionId = session.id;
    _capabilities = TransferCapabilities(session.capabilities);
  }

  Future<void> _disconnect(ConnectionProfile profile) => container
      .read(connectionSessionProvider(profile.id).notifier)
      .disconnect();

  Future<void> _sql(String text) async {
    final events = await container
        .read(queryRepositoryProvider)
        .execute(ExecuteRequest(sessionId: _sessionId, text: text))
        .toList();
    final errors = events.whereType<ErrorEvent>();
    if (errors.isNotEmpty) throw StateError('$text failed: ${errors.first}');
  }

  // awk keeps the 1 GiB file out of the app's own memory.
  Future<File> _generateCsv(Directory scratch) async {
    final file = File('${scratch.path}/import.csv');
    const rowBytes = 97;
    final rows = _importFileBytes ~/ rowBytes;
    final result = await Process.run('sh', [
      '-c',
      'awk -v n=$rows \'BEGIN { print "id,name,amount,created,active,payload"; '
          'for (i = 1; i <= n; i++) printf "%d,customer %d,%d.%02d,2026-01-02 03:04:05+00,%s,'
          'a payload of about forty characters\\n", i, i, i, i % 100, '
          '(i % 2 == 0 ? "true" : "false") }\' > ${file.path}',
    ]);
    if (result.exitCode != 0) {
      throw StateError('could not generate the CSV: ${result.stderr}');
    }
    return file;
  }

  Future<void> _export(Directory scratch, TransferFormat format) async {
    final source = TableExportSource(
      title: _exportTable,
      sessionId: _sessionId,
      table: const TableRef(schema: 'public', table: _exportTable),
    );
    final provider = exportControllerProvider(source);
    final subscription = container.listen(provider, (_, _) {});
    try {
      await _until(
        'export formats',
        () => container.read(provider).formatsLoaded,
      );
      final controller = container.read(provider.notifier)
        ..selectFormat(format);
      final destination = File('${scratch.path}/export.${format.extension}');
      await report.peakDuring(
        'Export $_exportRows rows to ${format.label}',
        () async {
          await controller.start(destination);
        },
      );
      final state = container.read(provider);
      if (state.completed == null || state.completed!.rows != _exportRows) {
        throw StateError('export did not finish: ${state.failure}');
      }
      await destination.delete();
    } finally {
      subscription.close();
    }
  }

  Future<void> _import(File file) async {
    final context = ImportContext(
      connectionId: _connectionId,
      sessionId: _sessionId,
      origin: const NamespaceOrigin(database: '', schema: 'public'),
      capabilities: _capabilities,
    );
    final provider = importControllerProvider(context);
    final subscription = container.listen(provider, (_, _) {});
    try {
      await _until(
        'import formats',
        () => container.read(provider).supported.importFormats.isNotEmpty,
      );
      final controller = container.read(provider.notifier);
      await controller.chooseFile(file);
      controller
        ..selectTargetKind(ImportTargetKind.newTable)
        ..setNewTableName(_importTable);
      await controller.next();
      await controller.next();
      await _until('DDL review', () => !container.read(provider).ddlLoading);
      await report.peakDuring('Import 1 GiB CSV', controller.run);
      final summary = container.read(provider).summary;
      if (summary == null || summary.rowsCommitted == 0) {
        throw StateError(
          'import did not finish: ${container.read(provider).runFailure}',
        );
      }
    } finally {
      subscription.close();
    }
  }

  Future<void> _until(String what, bool Function() done) async {
    final deadline = DateTime.now().add(const Duration(minutes: 5));
    while (!done()) {
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException('timed out waiting for $what');
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }
}
