import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core_client/core_supervisor.dart';
import '../../connections/application/connections_controller.dart';
import '../../core_status/core_status_controller.dart';

final assistantAvailableProvider = Provider<bool>((ref) {
  final status = ref.watch(coreStatusProvider);
  return status is CoreConnected &&
      status.info.capabilities.contains('assistant');
});

const productionBlockReason = 'The assistant is off on production connections.';

const unknownConnectionReason =
    'The assistant is off until the connection details are loaded.';

/// Core does not refuse production yet (ADR 0040), so the app does.
final assistantBlockReasonProvider = Provider.family<String?, String>((
  ref,
  connectionId,
) {
  final profile = ref
      .watch(connectionsControllerProvider)
      .value
      ?.where((c) => c.id == connectionId)
      .firstOrNull;
  if (profile == null) return unknownConnectionReason;
  return profile.production ? productionBlockReason : null;
});
