import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../connections/application/connection_session.dart';

final rbacAvailableProvider = Provider.family<bool, String>(
  (ref, connectionId) =>
      ref
          .watch(connectionCapabilitiesProvider(connectionId))
          ?.contains('user_manager') ??
      false,
);

final rbacSessionIdProvider = Provider.family<String?, String>(
  (ref, connectionId) =>
      ref.watch(connectionSessionProvider(connectionId)).sessionId,
);

class RbacReadOnly extends Notifier<bool> {
  RbacReadOnly(this.connectionId);

  final String connectionId;

  @override
  bool build() => false;

  void markReadOnly() => state = true;
}

/// Set after the first UNSUPPORTED answer to a preview or apply: the proto has
/// no read-only flag.
final rbacReadOnlyProvider =
    NotifierProvider.family<RbacReadOnly, bool, String>(RbacReadOnly.new);
