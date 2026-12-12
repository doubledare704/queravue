import 'package:flutter/material.dart';

class Palette {
  Palette(this.scheme);
  final ColorScheme scheme;
  Color series(int i) {
    const light = [
      0xff0072b2,
      0xffd55e00,
      0xff00845f,
      0xffad508c,
      0xff986a00,
      0xff368bb5,
      0xff333333,
    ];
    const dark = [
      0xff56b4e9,
      0xffff9944,
      0xff43d7ae,
      0xffe794c7,
      0xfff0e442,
      0xff8aaeff,
      0xffeeeeee,
    ];
    return Color(
      (scheme.brightness == Brightness.dark ? dark : light)[i % light.length],
    );
  }

  TextStyle get label =>
      TextStyle(color: scheme.onSurfaceVariant, fontSize: 11);
  TextStyle get tooltip =>
      TextStyle(color: scheme.onInverseSurface, fontSize: 12);
}
