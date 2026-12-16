// Assistant panel frame times while a fake provider streams 2,000 tokens, in
// profile mode against the real core: make test-perf-assistant.
// Method and results: docs/perf/iteration-18.md. Raster times read zero on
// this macOS backend, so only the UI thread is asserted.
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/app.dart';
import 'package:queravue/core_client/core_supervisor.dart';
import 'package:queravue/features/assistant/application/assistant_panel_controller.dart';
import 'package:queravue/features/assistant/application/assistant_providers_controller.dart';
import 'package:queravue/features/assistant/data/assistant_repository.dart';
import 'package:queravue/features/assistant/domain/assistant_models.dart';
import 'package:queravue/features/connections/application/connection_session.dart';
import 'package:queravue/features/connections/application/connections_controller.dart';
import 'package:queravue/features/connections/data/connections_repository.dart';
import 'package:queravue/features/connections/domain/models.dart';
import 'package:queravue/features/core_status/core_status_controller.dart';
import 'package:queravue/features/editor/application/editor_tabs.dart';

import 'support/settle.dart';

String _env(String key, String fallback) =>
    Platform.environment[key] ?? fallback;

const _charsPerToken = 4;
const _tokens = 2000;
const _tokensPerChunk = 10;
const _chunkGap = Duration(milliseconds: 50);

class _StreamingProvider {
  _StreamingProvider._(this._server);

  final HttpServer _server;

  static Future<_StreamingProvider> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final provider = _StreamingProvider._(server);
    server.listen(provider._serve);
    return provider;
  }

  String get baseUrl => 'http://127.0.0.1:${_server.port}/v1';

  static String _reply() {
    final words = [
      'orders',
      'customers',
      'joined',
      'grouped',
      'by',
      'customer',
      'and',
      'summed',
    ];
    final explanation = StringBuffer();
    var i = 0;
    while (explanation.length < _tokens * _charsPerToken - 120) {
      explanation.write('${words[i++ % words.length]} ');
      if (i % 14 == 0) explanation.write('\n');
    }
    return jsonEncode({
      'sql': 'SELECT customer_id, count(*) FROM orders GROUP BY customer_id',
      'explanation': explanation.toString(),
    });
  }

  Future<void> _serve(HttpRequest request) async {
    await utf8.decodeStream(request);
    request.response.headers.contentType = ContentType('text', 'event-stream');
    final reply = _reply();
    const step = _tokensPerChunk * _charsPerToken;
    for (var at = 0; at < reply.length; at += step) {
      final piece = reply.substring(at, (at + step).clamp(0, reply.length));
      request.response.write(
        'data: ${jsonEncode({
          'choices': [
            {
              'delta': {'content': piece},
            },
          ],
        })}\n\n',
      );
      await request.response.flush();
      await Future<void>.delayed(_chunkGap);
    }
    request.response.write(
      'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n'
      'data: [DONE]\n\n',
    );
    await request.response.close();
  }

  Future<void> close() => _server.close(force: true);
}

double _percentile(List<double> sorted, double p) =>
    sorted[((sorted.length - 1) * p).round()];

Map<String, num> _stats(List<double> millis) {
  final sorted = [...millis]..sort();
  return {
    'frames': sorted.length,
    'p50': _percentile(sorted, 0.50),
    'p90': _percentile(sorted, 0.90),
    'p95': _percentile(sorted, 0.95),
    'p99': _percentile(sorted, 0.99),
    'worst': sorted.last,
    'over_16_7': sorted.where((m) => m > 16.7).length,
  };
}

double _mib(int bytes) => bytes / (1024 * 1024);

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets(
    'the assistant panel stays smooth while a 2,000-token reply streams',
    timeout: const Timeout(Duration(minutes: 4)),
    (tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final fake =
          await tester.runAsync(_StreamingProvider.start) as _StreamingProvider;
      addTearDown(fake.close);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const QueravueApp(),
        ),
      );
      await pumpUntilServer(
        tester,
        'core connected',
        () async => container.read(coreStatusProvider) is CoreConnected,
      );
      await container.read(connectionsControllerProvider.future);

      final connections = container.read(connectionsRepositoryProvider);
      final dev = await connections.create(
        ConnectionProfile(
          name: 'perf assistant dev',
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
      addTearDown(() => connections.delete(dev.id));
      await container.read(connectionsControllerProvider.notifier).reload();
      container.read(selectedConnectionProvider.notifier).select(dev.id);
      final session = await tester.runAsync(
        () => container
            .read(connectionSessionProvider(dev.id).notifier)
            .connect(),
      );
      expect(session, isNotNull);
      await tester.runAsync(
        () => container
            .read(assistantRepositoryProvider)
            .saveProvider(
              AssistantProviderConfig(
                name: 'fake',
                kind: ProviderKind.openAiCompatible,
                baseUrl: fake.baseUrl,
                model: 'fake-model',
              ),
              apiKey: 'sk-fake',
            ),
      );
      container.invalidate(assistantProvidersProvider);

      container.read(editorTabsProvider.notifier).openQueryWithSql(dev.id, '');
      await settle(tester);
      final tab = container.read(editorTabsProvider).activeFor(dev.id)!;
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(seconds: 10)),
      );
      final rssClosed = ProcessInfo.currentRss;

      await tapAndSettle(tester, find.byKey(const Key('assistant-toggle')));
      expect(find.byKey(const Key('assistant-panel')), findsOneWidget);
      tester
              .widget<TextField>(find.byKey(const Key('assistant-prompt')))
              .controller!
              .text =
          'orders per customer';
      await settle(tester);
      final rssOpen = ProcessInfo.currentRss;

      final build = <double>[];
      final raster = <double>[];
      final total = <double>[];
      void record(List<FrameTiming> timings) {
        for (final t in timings) {
          build.add(t.buildDuration.inMicroseconds / 1000);
          raster.add(t.rasterDuration.inMicroseconds / 1000);
          total.add(t.totalSpan.inMicroseconds / 1000);
        }
      }

      binding.addTimingsCallback(record);
      final streaming = Stopwatch()..start();
      await tester.tap(find.byKey(const Key('assistant-ask')));
      var streamedPeak = 0;
      final deadline = DateTime.now().add(const Duration(seconds: 60));
      var panel = container.read(assistantPanelProvider(tab.id));
      while (panel.reply == null && panel.phase != AssistantPhase.failed) {
        await tester.pump(const Duration(milliseconds: 16));
        panel = container.read(assistantPanelProvider(tab.id));
        streamedPeak = panel.streamed.length;
        if (DateTime.now().isAfter(deadline)) {
          fail(
            'the reply never ended: phase ${panel.phase}, '
            '${panel.streamed.length} chars streamed, '
            'failure ${panel.failure}, after ${streaming.elapsedMilliseconds} ms; '
            'snack bars: ${find.descendant(of: find.byType(SnackBar), matching: find.byType(Text)).evaluate().map((e) => (e.widget as Text).data).toList()}',
          );
        }
      }
      streaming.stop();
      expect(panel.failure, isNull, reason: 'the stream failed');
      await tester.pump(const Duration(milliseconds: 200));
      binding.removeTimingsCallback(record);
      final rssAfter = ProcessInfo.currentRss;
      await settle(tester);

      expect(streamedPeak, greaterThan(_tokens * _charsPerToken * 3 ~/ 4));
      final report = <String, Object?>{
        'mode': kProfileMode ? 'profile' : 'debug',
        'streamed_chars': streamedPeak,
        'stream_ms': streaming.elapsedMilliseconds,
        'build_ms': _stats(build),
        'raster_ms': _stats(raster),
        'total_span_ms': _stats(total),
        'rss_panel_closed_mib': _mib(rssClosed),
        'rss_panel_open_mib': _mib(rssOpen),
        'rss_after_stream_mib': _mib(rssAfter),
      };
      binding.reportData = {...?binding.reportData, ...report};
      debugPrint('ASSISTANT PERF ${jsonEncode(report)}');

      if (kProfileMode) {
        expect(
          _percentile([...build]..sort(), 0.95),
          lessThan(16),
          reason: 'p95 UI frame build time while streaming',
        );
        expect(_mib(rssAfter - rssClosed), lessThan(15));
      }
    },
  );
}
