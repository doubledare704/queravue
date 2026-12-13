import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

abstract interface class ImageClipboard {
  /// Puts [png] on the system clipboard; false where the platform has no
  /// image clipboard bridge.
  Future<bool> writePng(Uint8List png);
}

final imageClipboardProvider = Provider<ImageClipboard>(
  (_) => const PlatformImageClipboard(),
);

class PlatformImageClipboard implements ImageClipboard {
  const PlatformImageClipboard();

  static const _channel = MethodChannel('queravue/clipboard');

  @override
  Future<bool> writePng(Uint8List png) async {
    try {
      return await _channel.invokeMethod<bool>('writePng', png) ?? false;
    } on MissingPluginException {
      return false;
    }
  }
}
