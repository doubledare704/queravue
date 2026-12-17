import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'golden_platform.dart';

// 0.02% of the pixels: the largest runner difference seen so far is 0.01%.
const _maxRasterizationDiff = 0.0002;

class BuilderGoldenComparator extends LocalFileComparator {
  BuilderGoldenComparator(
    super.testFile, {
    this.maxDiff = _maxRasterizationDiff,
    bool? comparable,
  }) : comparable = comparable ?? goldensAreComparable;

  final double maxDiff;
  final bool comparable;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    if (!comparable) return true;
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    try {
      // Rasterization can differ slightly between macOS runners.
      if (result.passed || result.diffPercent <= maxDiff) {
        return true;
      }
      throw FlutterError(await generateFailureOutput(result, golden, basedir));
    } finally {
      result.dispose();
    }
  }
}

void useBuilderGoldenComparator() {
  final current = goldenFileComparator;
  if (current is LocalFileComparator) {
    goldenFileComparator = BuilderGoldenComparator(
      current.basedir.resolve('builder_golden_test.dart'),
    );
    addTearDown(() => goldenFileComparator = current);
  }
}
