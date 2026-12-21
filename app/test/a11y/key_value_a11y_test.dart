import 'dart:convert';

import 'package:fixnum/fixnum.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/core_client/gen/queravue/v1/keyvalue.pb.dart';
import 'package:queravue/features/keyvalue/data/key_value_repository.dart';
import 'package:queravue/features/keyvalue/presentation/key_value_workspace.dart';

import '../support/a11y.dart';

class _Keys extends KeyValueRepository {
  _Keys() : super(() => throw StateError('Network access in test'));

  @override
  Future<ListKvDatabasesResponse> databases(String session) async =>
      ListKvDatabasesResponse();

  @override
  Stream<ScanKeysResponse> scan(ScanKeysRequest request) => Stream.value(
    ScanKeysResponse(
      keys: [KeySummary(key: utf8.encode('users:1'))],
      scanned: Int64.ONE,
      done: true,
    ),
  );
}

void main() {
  testScreenAccessibility('key-value view', (tester, theme) async {
    useWindow(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [keyValueRepositoryProvider.overrideWithValue(_Keys())],
        child: MaterialApp(
          theme: theme,
          home: const Scaffold(body: KeyValueWorkspace(session: 's1')),
        ),
      ),
    );
    await tester.pumpAndSettle();
  });
}
