import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:queravue/shared/theme.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  for (final (name, theme) in [('light', lightTheme), ('dark', darkTheme)]) {
    test('text tokens meet WCAG AA on every surface ($name)', () {
      final c = theme.colorScheme;
      final surfaces = [
        c.surface,
        c.surfaceContainerLow,
        c.surfaceContainer,
        c.surfaceContainerHigh,
        c.surfaceContainerHighest,
      ];
      final texts = {
        'onSurface': c.onSurface,
        'onSurfaceVariant': c.onSurfaceVariant,
        'outline': c.outline,
      };
      for (final surface in surfaces) {
        for (final MapEntry(:key, :value) in texts.entries) {
          expect(_contrast(value, surface), greaterThan(4.5), reason: key);
        }
      }
      for (final accent in [c.primary, c.error, c.success, c.warning]) {
        expect(_contrast(accent, c.surface), greaterThan(4.5));
      }
    });
  }
}
