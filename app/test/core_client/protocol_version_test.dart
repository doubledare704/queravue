import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:queravue/core_client/agent_launcher.dart';

void main() {
  test('appProtocolVersion matches the core ProtocolVersion', () {
    final source = File('../core/internal/version/version.go')
        .readAsStringSync();
    final declared = RegExp(
      r'^const ProtocolVersion uint32 = (\d+)',
      multiLine: true,
    ).firstMatch(source);

    expect(declared, isNotNull, reason: 'ProtocolVersion not found');
    expect(appProtocolVersion, int.parse(declared!.group(1)!));
  });
}
