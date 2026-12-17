import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'support/golden_platform.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  final current = goldenFileComparator;
  if (!goldensAreComparable && current is LocalFileComparator) {
    goldenFileComparator = RenderOnlyGoldenComparator(
      current.basedir.resolve('golden_platform.dart'),
    );
  }
  await testMain();
}
