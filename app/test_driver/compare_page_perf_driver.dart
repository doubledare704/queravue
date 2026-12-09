import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  timeout: const Duration(minutes: 20),
  responseDataCallback: (data) async {
    if (data == null) return;
    final out = Directory('build/perf')..createSync(recursive: true);
    File('${out.path}/compare_page_perf.json')
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(data));
    stdout.writeln('wrote ${out.path}/compare_page_perf.json');
  },
);
