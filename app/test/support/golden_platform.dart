import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

// The golden PNGs are rendered on macOS; other OSes rasterize text and shapes differently.
final bool goldensAreComparable =
    Platform.isMacOS &&
    Platform.environment['QUERAVUE_RENDER_ONLY_GOLDENS'] == null;

class RenderOnlyGoldenComparator extends LocalFileComparator {
  RenderOnlyGoldenComparator(super.testFile);

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async => true;
}
