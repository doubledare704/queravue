import 'package:flutter/painting.dart';

class LabelCache {
  final _layouts =
      <(String, TextStyle, double, TextScaler, TextDirection), TextPainter>{};
  int get length => _layouts.length;
  TextPainter layout(
    String text,
    TextStyle style,
    double width, {
    TextScaler textScaler = TextScaler.noScaling,
    TextDirection textDirection = TextDirection.ltr,
  }) {
    final key = (text, style, width, textScaler, textDirection);
    final cached = _layouts.remove(key);
    if (cached != null) return _layouts[key] = cached;
    if (length >= 256) _layouts.remove(_layouts.keys.first)!.dispose();
    return _layouts[key] = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: textDirection,
      textScaler: textScaler,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: width);
  }

  void dispose() {
    for (final label in _layouts.values) {
      label.dispose();
    }
    _layouts.clear();
  }
}
