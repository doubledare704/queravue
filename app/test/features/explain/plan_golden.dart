import 'package:flutter_test/flutter_test.dart';

import '../../support/builder_golden_comparator.dart';

Future<void> expectPlanGolden(Finder frame, String path) async {
  final current = goldenFileComparator;
  if (current is LocalFileComparator) {
    // Icon edges varied by up to 10 of 851,200 pixels across macOS runners.
    goldenFileComparator = BuilderGoldenComparator(
      current.basedir.resolve('plan_golden.dart'),
      maxDiff: 0.000012,
    );
  }
  try {
    await expectLater(frame, matchesGoldenFile(path));
  } finally {
    goldenFileComparator = current;
  }
}
