import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/golden_platform.dart';

class _TolerantGoldenComparator extends LocalFileComparator {
  _TolerantGoldenComparator(super.testFile, {required this.tolerance});

  final double tolerance;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    if (!goldensAreComparable) return true;
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (!result.passed && result.diffPercent <= tolerance) return true;
    if (!result.passed) {
      final error = await generateFailureOutput(result, golden, basedir);
      throw FlutterError(error);
    }
    return true;
  }
}

void installChartGoldenComparator(
  String testFileName, {
  // Absorbs minor cross-host Skia anti-aliasing jitter (<= 0.01% observed on CI).
  double tolerance = 0.002,
}) {
  late GoldenFileComparator previous;
  setUpAll(() {
    previous = goldenFileComparator;
    if (previous is LocalFileComparator) {
      goldenFileComparator = _TolerantGoldenComparator(
        (previous as LocalFileComparator).basedir.resolve(testFileName),
        tolerance: tolerance,
      );
    }
  });
  tearDownAll(() {
    goldenFileComparator = previous;
  });
}
