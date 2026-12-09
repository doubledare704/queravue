// Shared by the Iteration 16 exit tests (make test-e2e-compare, test-e2e-sync).
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/app.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';

const scratchPassword = 'queravue';

String requiredEnv(String key) {
  final value = Platform.environment[key];
  if (value == null || value.isEmpty) {
    fail('$key is not set; run it through make');
  }
  return value;
}

Future<ProviderContainer> bootApp(WidgetTester tester) async {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(container: container, child: const QueravueApp()),
  );
  final deadline = DateTime.now().add(const Duration(seconds: 60));
  while (container.read(coreStatusProvider) is! CoreConnected) {
    if (DateTime.now().isAfter(deadline)) {
      fail('timed out waiting for the core');
    }
    await tester.pump(const Duration(milliseconds: 100));
  }
  return container;
}

/// Runs [body] outside the fake-async zone so real gRPC calls complete.
Future<T> real<T>(WidgetTester tester, Future<T> Function() body) async =>
    (await tester.runAsync(body)) as T;

Future<ConnectionProfile> createPostgres(
  WidgetTester tester,
  ProviderContainer container,
  String name,
  String database, {
  required String port,
  bool production = false,
}) => real(
  tester,
  () => container
      .read(connectionsRepositoryProvider)
      .create(
        ConnectionProfile(
          name: name,
          engineId: 'postgres',
          production: production,
          params: {
            'host': '127.0.0.1',
            'port': port,
            'database': database,
            'user': 'queravue',
            'sslmode': 'disable',
          },
        ),
        password: scratchPassword,
      ),
);

Future<ConnectionProfile> createMongo(
  WidgetTester tester,
  ProviderContainer container,
  String name,
  String database, {
  bool production = false,
}) => real(
  tester,
  () => container
      .read(connectionsRepositoryProvider)
      .create(
        ConnectionProfile(
          name: name,
          engineId: 'mongodb',
          production: production,
          params: {
            'hosts': 'localhost:27017',
            'replica_set': 'rs0',
            'database': database,
          },
        ),
      ),
);

/// Tells the orchestrator [name] is reached and waits for its go-ahead.
Future<void> handshake(WidgetTester tester, String name) async {
  final dir = requiredEnv('QV_E2E_DIR');
  File('$dir/$name.ready').writeAsStringSync('');
  final go = File('$dir/$name.go');
  final deadline = DateTime.now().add(const Duration(minutes: 2));
  while (!go.existsSync()) {
    if (DateTime.now().isAfter(deadline)) fail('no go-ahead for $name');
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
  }
}
