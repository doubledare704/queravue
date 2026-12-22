// Round trip for "Copy tile as PNG" on Windows and Linux: write through the
// runner's channel, read the system clipboard back with an OS tool.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:queravue/features/dashboard/data/image_clipboard.dart';

const _width = 4;
const _height = 3;

const _opaqueRed = 0xFFFF0000;
const _opaqueGreen = 0xFF00FF00;
const _opaqueBlue = 0xFF0000FF;
const _halfAlphaWhite = 0x80FFFFFF;
const _clear = 0x00000000;
const _opaqueMid = 0xFF336699;

// Row-major ARGB: distinct corners, one translucent and one clear pixel.
const _argb = <int>[
  _opaqueRed, _opaqueMid, _opaqueMid, _opaqueGreen, //
  _opaqueMid, _halfAlphaWhite, _clear, _opaqueMid,
  _opaqueBlue, _opaqueMid, _opaqueMid, 0xFFFFFF00,
];

Future<Uint8List> _sourcePng() async {
  final rgba = Uint8List(_width * _height * 4);
  for (var i = 0; i < _argb.length; i++) {
    final p = _argb[i];
    rgba.setAll(i * 4, [(p >> 16) & 0xFF, (p >> 8) & 0xFF, p & 0xFF, p >> 24]);
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(rgba);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: _width,
    height: _height,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final image =
      (await (await descriptor.instantiateCodec()).getNextFrame()).image;
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

Future<Uint8List> _rgbaOf(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  expect([image.width, image.height], [_width, _height]);
  return (await image.toByteData())!.buffer.asUint8List();
}

Future<void> _expectSamePixels(
  Uint8List actualPng, {
  bool ignoreAlpha = false,
}) async {
  final expected = await _rgbaOf(await _sourcePng());
  final actual = await _rgbaOf(actualPng);
  for (var px = 0; px < _width * _height; px++) {
    final opaque = expected[px * 4 + 3] == 255;
    if (ignoreAlpha && !opaque) continue;
    final channels = ignoreAlpha ? 3 : 4;
    for (var c = 0; c < channels; c++) {
      final tolerance = c == 3 ? 1 : 0;
      expect(
        (actual[px * 4 + c] - expected[px * 4 + c]).abs(),
        lessThanOrEqualTo(tolerance),
        reason: 'pixel $px channel $c',
      );
    }
  }
}

Future<Uint8List> _readBackLinux() async {
  final r = await Process.run('xclip', [
    '-selection',
    'clipboard',
    '-t',
    'image/png',
    '-o',
  ], stdoutEncoding: null);
  expect(r.exitCode, 0, reason: '${r.stderr}');
  return Uint8List.fromList(r.stdout as List<int>);
}

const _windowsReadBack = r'''
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$png = [Windows.Forms.Clipboard]::GetData('PNG')
[IO.File]::WriteAllBytes($args[0], $png.ToArray())
[Windows.Forms.Clipboard]::GetImage().Save($args[1], [Drawing.Imaging.ImageFormat]::Png)
''';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('writePng returns false for an undecodable PNG', () async {
    expect(
      await const PlatformImageClipboard().writePng(Uint8List.fromList([1, 2])),
      isFalse,
    );
  }, skip: !(Platform.isLinux || Platform.isWindows));

  test('writePng puts the exact pixels on the system clipboard', () async {
    expect(
      await const PlatformImageClipboard().writePng(await _sourcePng()),
      isTrue,
    );

    if (Platform.isLinux) {
      await _expectSamePixels(await _readBackLinux());
      return;
    }
    final dir = await Directory.systemTemp.createTemp('qv_clip');
    final pngFile = '${dir.path}/format.png';
    final bitmapFile = '${dir.path}/bitmap.png';
    final script = File('${dir.path}/read.ps1')
      ..writeAsStringSync(_windowsReadBack);
    final r = await Process.run('powershell', [
      '-STA',
      '-NoProfile',
      '-File',
      script.path,
      pngFile,
      bitmapFile,
    ]);
    expect(r.exitCode, 0, reason: '${r.stderr}');
    await _expectSamePixels(File(pngFile).readAsBytesSync());
    // .NET's bitmap conversion of the DIB may drop alpha; colours and rows must match.
    await _expectSamePixels(
      File(bitmapFile).readAsBytesSync(),
      ignoreAlpha: true,
    );
    await dir.delete(recursive: true);
  }, skip: !(Platform.isLinux || Platform.isWindows));
}
