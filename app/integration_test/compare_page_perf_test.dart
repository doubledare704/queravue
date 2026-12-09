// Row-page latency of a 1,000,000-row data diff through the real core: gRPC plus Dart decoding.
// Needs a PostgreSQL with the schemas rv_src.orders and rv_tgt.orders (1,000,000 rows each, every row changed), e.g.
//   create table rv_src.orders as select g id, 'cust'||g customer, 'open' status from generate_series(1,1000000) g;
//   create table rv_tgt.orders as select g id, 'cust'||g customer, 'closed' status from generate_series(1,1000000) g;
//   alter table rv_src.orders add primary key (id); alter table rv_tgt.orders add primary key (id);
//
//   cd app && QUERAVUE_E2E=1 QUERAVUE_CONFIG_DIR=$(mktemp -d) QV_PERF_PG_PORT=5432 flutter drive --profile -d macos \
//     --driver=test_driver/compare_page_perf_driver.dart --target=integration_test/compare_page_perf_test.dart
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/features/compare/data/compare_repository.dart';
import 'package:queravue/features/compare/domain/compare_models.dart';
import 'package:queravue/features/compare/domain/data_compare_models.dart';

import 'support/iter16_e2e.dart';

const _pages = 10000;
const _pageSize = 100;

num _percentile(List<int> sorted, double p) =>
    sorted[((sorted.length - 1) * p).round()];

Map<String, num> _summary(List<int> micros) {
  final sorted = [...micros]..sort();
  return {
    'calls': sorted.length,
    'p50_ms': _percentile(sorted, 0.5) / 1000,
    'p95_ms': _percentile(sorted, 0.95) / 1000,
    'max_ms': sorted.last / 1000,
  };
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('a page of a 1,000,000-row diff comes back within budget', (
    tester,
  ) async {
    final container = await bootApp(tester);
    final port = Platform.environment['QV_PERF_PG_PORT'] ?? '5432';
    final profile = await createPostgres(
      tester,
      container,
      'rowview-perf',
      'queravue',
      port: port,
    );
    final repo = container.read(compareRepositoryProvider);
    final side = CompareSideRef(
      connectionId: profile.id,
      database: 'queravue',
    );
    const pair = TablePairConfig(
      source: TableRefModel(table: 'orders', schema: 'rv_src'),
      target: TableRefModel(table: 'orders', schema: 'rv_tgt'),
      keyColumns: ['id'],
    );

    final diffTimer = Stopwatch()..start();
    final diffId = await real(tester, () async {
      String? id;
      await for (final event in repo.startDataDiff(side, side, [pair])) {
        if (event is DataDiffDoneEvent) id = event.diffId;
      }
      return id!;
    });
    diffTimer.stop();

    final pageMicros = <int>[];
    final pairMicros = <int>[];
    final firstPage = await real(tester, () async {
      var token = '';
      DiffRowsPage? first;
      for (var i = 0; i < _pages; i++) {
        final timer = Stopwatch()..start();
        final page = await repo.listDiffRows(
          diffId,
          pair: 0,
          pageToken: token,
          pageSize: _pageSize,
        );
        timer.stop();
        pageMicros.add(timer.elapsedMicroseconds);
        first ??= page;
        token = page.nextPageToken;
        if (token.isEmpty) break;
        if (i % 10 == 0) {
          final keys = page.rows.take(1).map((r) => r.key).toList();
          final detail = Stopwatch()..start();
          await repo.getRowPairs(diffId, pair: 0, keys: keys);
          detail.stop();
          pairMicros.add(detail.elapsedMicroseconds);
        }
      }
      return first!;
    });
    expect(firstPage.rows, isNotEmpty);

    binding.reportData = {
      'rows_in_diff': 1000000,
      'diff_seconds': diffTimer.elapsedMilliseconds / 1000,
      'page_size': _pageSize,
      'list_diff_rows': _summary(pageMicros),
      'list_diff_rows_last_1000_pages': _summary(
        pageMicros.sublist(pageMicros.length - 1000),
      ),
      'get_row_pairs_one_key': _summary(pairMicros),
    };
    debugPrint('COMPARE PAGE PERF ${binding.reportData}');
    expect(_percentile([...pageMicros]..sort(), 0.95), lessThan(200000));
  });
}
