import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/features/crash_reports/application/crash_report_store.dart';
import 'package:queravue/features/crash_reports/application/crash_report_text.dart';

const seededPassword = 'hunter2-s3cr3t';
const seededRowValue = 'alice@example.com-row-value';

void main() {
  late Directory dir;
  late CrashReportStore store;
  late FlutterExceptionHandler? originalFlutterHandler;
  late ErrorCallback? originalDispatcherHandler;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('crash-reports-');
    store = CrashReportStore(dir);
    originalFlutterHandler = FlutterError.onError;
    originalDispatcherHandler = PlatformDispatcher.instance.onError;
    FlutterError.onError = (_) {};
    installCrashReporting(store);
  });

  tearDown(() {
    FlutterError.onError = originalFlutterHandler;
    PlatformDispatcher.instance.onError = originalDispatcherHandler;
    dir.deleteSync(recursive: true);
  });

  final secretError = StateError(
    'password=$seededPassword while reading row $seededRowValue',
  );
  final stack = StackTrace.fromString(
    '#0  main (file:///Users/jane/proj/lib/main.dart:10:3)\n'
    '#1  run (package:queravue/app.dart:5:1)\n'
    'token: $seededPassword',
  );

  test('a forced Flutter error writes a redacted report', () {
    FlutterError.onError!(
      FlutterErrorDetails(exception: secretError, stack: stack),
    );
    final reports = store.unseen();
    expect(reports, hasLength(1));
    final text = reports.single.readAsStringSync();
    expect(text, contains('source: FlutterError.onError'));
    expect(text, contains('error: StateError'));
    expect(text, contains('main.dart:10:3'));
    expect(text, contains('package:queravue/app.dart:5:1'));
    expect(text, isNot(contains('/Users/jane')));
  });

  test('a forced uncaught async error writes a redacted report', () {
    expect(PlatformDispatcher.instance.onError!(secretError, stack), isTrue);
    expect(
      store.unseen().single.readAsStringSync(),
      contains('source: PlatformDispatcher.onError'),
    );
  });

  test('canary: a seeded password and row value never reach a report', () {
    FlutterError.onError!(
      FlutterErrorDetails(exception: secretError, stack: stack),
    );
    PlatformDispatcher.instance.onError!(secretError, stack);
    for (final file in store.unseen()) {
      final text = file.readAsStringSync();
      expect(text, isNot(contains(seededPassword)));
      expect(text, isNot(contains(seededRowValue)));
    }
  });

  test('reports are unseen until marked seen', () {
    PlatformDispatcher.instance.onError!(secretError, stack);
    expect(store.unseen(), hasLength(1));
    store.markSeen();
    expect(store.unseen(), isEmpty);
  });

  test('the GitHub issue URL stays under the length limit', () {
    final uri = githubIssueUri('x' * 50000);
    expect(uri.toString().length, lessThanOrEqualTo(githubIssueUrlLimit));
    expect(uri.queryParameters['body'], contains('truncated'));
  });
}
