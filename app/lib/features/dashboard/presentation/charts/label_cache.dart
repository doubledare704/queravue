import 'package:flutter/painting.dart';

class LabelCache {
  final _layouts = <(String, TextStyle, double), TextPainter>{};
  int get length => _layouts.length;
  TextPainter layout(String text, TextStyle style, double width) {
    final key = (text, style, width);
    final cached = _layouts.remove(key);
    if (cached != null) return _layouts[key] = cached;
    if (length >= 256) _layouts.remove(_layouts.keys.first)!.dispose();
    return _layouts[key] = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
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
