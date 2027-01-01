import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/updater.dart';

final updaterStatusProvider = FutureProvider<UpdaterStatus?>(
  (ref) => ref.watch(updaterProvider).status(),
);

final setAutomaticUpdateChecksProvider = Provider<Future<void> Function(bool)>(
  (ref) => (enabled) async {
    await ref.read(updaterProvider).setAutomaticChecks(enabled);
    ref.invalidate(updaterStatusProvider);
  },
);

final setBetaUpdatesProvider = Provider<Future<void> Function(bool)>(
  (ref) => (enabled) async {
    await ref.read(updaterProvider).setBeta(enabled);
    ref.invalidate(updaterStatusProvider);
  },
);
