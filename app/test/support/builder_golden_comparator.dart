import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

// 0.02% of the pixels: the largest runner difference seen so far is 0.01%.
const _maxRasterizationDiff = 0.0002;

class BuilderGoldenComparator extends LocalFileComparator {
  BuilderGoldenComparator(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    try {
      // Rasterization can differ slightly between macOS runners.
      if (result.passed || result.diffPercent <= _maxRasterizationDiff) {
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
