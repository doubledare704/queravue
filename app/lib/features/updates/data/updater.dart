import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class UpdaterStatus {
  const UpdaterStatus({required this.automaticChecks, this.beta = false});

  /// Null until the person has answered the first-launch question.
  final bool? automaticChecks;

  final bool beta;
}

abstract interface class Updater {
  /// Null where this build cannot update itself.
  Future<UpdaterStatus?> status();

  Future<void> setAutomaticChecks(bool enabled);

  Future<void> setBeta(bool enabled);

  Future<void> checkNow();
}

class PlatformUpdater implements Updater {
  const PlatformUpdater();

  static const _channel = MethodChannel('queravue/updates');

  @override
  Future<UpdaterStatus?> status() async {
    try {
      final status = await _channel.invokeMapMethod<String, Object?>('status');
      if (status == null) return null;
      return UpdaterStatus(
        automaticChecks: status['automaticChecks'] as bool?,
        beta: status['beta'] as bool? ?? false,
      );
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<void> setAutomaticChecks(bool enabled) =>
      _channel.invokeMethod('setAutomaticChecks', enabled);

  @override
  Future<void> setBeta(bool enabled) =>
      _channel.invokeMethod('setBeta', enabled);

  @override
  Future<void> checkNow() => _channel.invokeMethod('checkNow');
}

final updaterProvider = Provider<Updater>((_) => const PlatformUpdater());
